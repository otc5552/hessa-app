import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/strings.dart';

/// The live lesson call: a voice room for the whole group, with the camera as
/// something a person turns on for themselves.
///
/// Voice first on purpose. Six people on audio is about 200 kbit/s up and the
/// same down for every phone, which an ordinary mobile connection carries
/// comfortably, so the room needs no media server and costs nothing to run.
/// Video is a per-person switch that starts off, and the app does not touch the
/// camera until somebody turns it on.
///
/// Each phone holds one peer connection to each other participant (a mesh).
/// The signalling rides the same realtime channel the whiteboard uses, named
/// after the session, so a lesson still needs no extra server: whoever is in
/// the room announces itself, and each pair agrees on one side to send the
/// offer.
const _stunUrls = <String>[
  'stun:stun.l.google.com:19302',
  'stun:stun1.l.google.com:19302',
];

const _turnUrl = String.fromEnvironment('HESSA_TURN_URL');
const _turnUser = String.fromEnvironment('HESSA_TURN_USER');
const _turnCredential = String.fromEnvironment('HESSA_TURN_CREDENTIAL');

List<Map<String, dynamic>> iceServers() {
  final servers = <Map<String, dynamic>>[
    {'urls': _stunUrls},
  ];
  if (_turnUrl.isNotEmpty) {
    servers.add({
      'urls': _turnUrl,
      'username': _turnUser,
      'credential': _turnCredential,
    });
  }
  return servers;
}

/// True when this build carries a relay, which is what a strict network needs
/// for a direct connection to a classmate.
bool get relayConfigured => _turnUrl.isNotEmpty;

enum CallPhase {
  idle,
  starting,
  waiting,
  connecting,
  live,
  failed,
  ended,
}

/// One person in the room, as the screen needs to draw them.
class CallMember {
  CallMember({
    required this.id,
    required this.name,
    this.isMe = false,
    this.micOn = true,
    this.camOn = false,
    this.online = false,
  });

  final String id;
  String name;
  final bool isMe;
  bool micOn;
  bool camOn;
  bool online;

  RTCVideoRenderer? renderer;
}

class _Peer {
  _Peer({required this.id, required this.name});

  final String id;
  String name;

  RTCPeerConnection? pc;
  RTCRtpSender? audioSender;
  RTCRtpSender? videoSender;

  bool sentOffer = false;
  bool gotRemote = false;
  bool online = false;
  bool micOn = true;
  bool camOn = false;

  RTCVideoRenderer? renderer;
  int iceRestarts = 0;
  final List<Map<String, dynamic>> earlyCandidates = [];
}

class LiveCallController extends ChangeNotifier {
  LiveCallController({
    required this.db,
    required this.sessionId,
    required this.selfId,
    required this.selfName,
  });

  final SupabaseClient db;
  final String sessionId;
  final String selfId;
  final String selfName;

  CallPhase phase = CallPhase.idle;
  String? problem;

  bool micOn = true;
  bool camOn = false;
  bool speakerOn = true;

  final Map<String, _Peer> _peers = {};
  final Map<String, CallMember> _members = {};

  RealtimeChannel? _channel;
  bool _joined = false;
  bool _disposed = false;

  MediaStream? _micStream;
  MediaStreamTrack? _mic;
  MediaStream? _camStream;
  MediaStreamTrack? _cam;

  /// Everyone in the room, me first.
  List<CallMember> get members {
    final list = _members.values.toList();
    list.sort((a, b) {
      if (a.isMe != b.isMe) return a.isMe ? -1 : 1;
      return a.name.compareTo(b.name);
    });
    return list;
  }

  int get connectedCount => _peers.values.where((p) => p.online).length;

  bool get hasLocalVideo => _cam != null;

  // ---------------------------------------------------------------- lifecycle

  Future<void> start() async {
    if (_disposed) return;
    _set(CallPhase.starting);
    _members[selfId] = CallMember(id: selfId, name: selfName, isMe: true, online: true);
    await _openChannel();
    await _startMic();
    _announce();
    if (phase == CallPhase.starting) _set(CallPhase.waiting);
  }

  Future<void> _openChannel() async {
    final channel = db.channel(
      'call:$sessionId',
      opts: const RealtimeChannelConfig(self: false),
    );
    channel.onBroadcast(event: 'rtc', callback: (payload) => _onSignal(payload));
    channel.subscribe((status, error) {
      if (status == RealtimeSubscribeStatus.subscribed) {
        _joined = true;
        _announce();
      } else if (status == RealtimeSubscribeStatus.channelError) {
        _fail('مش قادرين نوصل لغرفة الحصة. اتأكد من الإنترنت وجرب تاني.');
      }
    });
    _channel = channel;
  }

  /// Microphone only. The camera is not opened here: nobody's camera turns on
  /// until that person asks for it.
  Future<void> _startMic() async {
    if (_mic != null) return;
    try {
      _micStream = await navigator.mediaDevices.getUserMedia({
        'audio': {
          'echoCancellation': true,
          'noiseSuppression': true,
          'autoGainControl': true,
        },
        'video': false,
      });
      final tracks = _micStream!.getAudioTracks();
      _mic = tracks.isEmpty ? null : tracks.first;
      if (_mic == null) {
        _fail('مفيش ميكروفون على الجهاز.');
        return;
      }
      micOn = _mic!.enabled;
      try {
        await Helper.setSpeakerphoneOn(speakerOn);
      } catch (_) {
        // No earpiece to route around on desktop and web.
      }
    } on PlatformException catch (e) {
      final denied = e.code == 'permissionDenied' ||
          (e.message ?? '').toLowerCase().contains('permission');
      _fail(denied
          ? 'الحصة محتاجة إذن الميكروفون. افتح إعدادات التطبيق واسمح بيه وجرب تاني.'
          : 'مش قادرين نشغل الميكروفون (${e.code}).');
    } catch (_) {
      _fail('مش قادرين نشغل الميكروفون.');
    }
    notifyListeners();
  }

  void _announce() {
    _send({'t': 'join', 'name': selfName, 'mic': micOn, 'cam': camOn});
  }

  // ---------------------------------------------------------------- signalling

  void _send(Map<String, dynamic> message) {
    final channel = _channel;
    if (channel == null || !_joined) return;
    channel.sendBroadcastMessage(event: 'rtc', payload: {...message, 'from': selfId});
  }

  Future<void> _onSignal(dynamic raw) async {
    if (_disposed || raw is! Map) return;
    final message = Map<String, dynamic>.from(raw);
    final from = message['from'] as String?;
    if (from == null || from == selfId) return;
    final to = message['to'] as String?;
    if (to != null && to != selfId) return;

    switch (message['t']) {
      case 'join':
        // Somebody arrived. Answer so they know we are here, and let the pair
        // rule decide who knocks.
        _member(from, message['name'] as String?);
        _send({'t': 'hello', 'to': from, 'name': selfName, 'mic': micOn, 'cam': camOn});
        if (selfId.compareTo(from) < 0) await _offer(from);
      case 'hello':
        _member(from, message['name'] as String?);
        if (selfId.compareTo(from) < 0) await _offer(from);
      case 'offer':
        _member(from, message['name'] as String?);
        await _acceptOffer(from, message);
      case 'answer':
        await _acceptAnswer(from, message);
      case 'ice':
        await _acceptCandidate(from, message);
      case 'state':
        final peer = _peers[from];
        final member = _members[from];
        final mic = message['mic'] == true;
        final cam = message['cam'] == true;
        if (peer != null) {
          peer.micOn = mic;
          peer.camOn = cam;
        }
        if (member != null) {
          member.micOn = mic;
          member.camOn = cam;
        }
        notifyListeners();
      case 'bye':
        await _dropPeer(from, announce: false);
    }
    _refreshPhase();
  }

  CallMember _member(String id, String? name) {
    final existing = _members[id];
    if (existing != null) {
      if (name != null && name.isNotEmpty) existing.name = name;
      return existing;
    }
    final created = CallMember(id: id, name: name?.isNotEmpty == true ? name! : 'مشارك');
    _members[id] = created;
    notifyListeners();
    return created;
  }

  Future<_Peer> _peerFor(String id, String? name) async {
    final existing = _peers[id];
    if (existing != null) {
      if (name != null && name.isNotEmpty) existing.name = name;
      if (existing.pc != null) return existing;
      await _createPeer(existing);
      return existing;
    }
    final created = _Peer(id: id, name: name?.isNotEmpty == true ? name! : 'مشارك');
    _peers[id] = created;
    await _createPeer(created);
    return created;
  }

  /// One peer connection per other participant. Both sides create the same two
  /// transceivers up front (one audio, one video), so turning a camera on later
  /// is a track swap on an existing sender and never a renegotiation.
  Future<void> _createPeer(_Peer peer) async {
    final pc = await createPeerConnection({
      'iceServers': iceServers(),
      'sdpSemantics': 'unified-plan',
      'bundlePolicy': 'max-bundle',
    });

    final audio = await pc.addTransceiver(
      kind: RTCRtpMediaType.RTCRtpMediaTypeAudio,
      init: RTCRtpTransceiverInit(direction: TransceiverDirection.SendRecv),
    );
    final video = await pc.addTransceiver(
      kind: RTCRtpMediaType.RTCRtpMediaTypeVideo,
      init: RTCRtpTransceiverInit(direction: TransceiverDirection.SendRecv),
    );
    peer.audioSender = audio.sender;
    peer.videoSender = video.sender;
    final mic = _mic;
    if (mic != null) await audio.sender.replaceTrack(mic);
    final cam = _cam;
    if (cam != null) await video.sender.replaceTrack(cam);

    pc.onIceCandidate = (candidate) {
      if (candidate.candidate == null || candidate.candidate!.isEmpty) return;
      _send({'t': 'ice', 'to': peer.id, 'c': candidate.toMap()});
    };

    pc.onTrack = (event) async {
      if (event.track.kind != 'video') return; // remote audio plays itself
      peer.renderer ??= RTCVideoRenderer();
      try {
        await peer.renderer!.initialize();
      } catch (_) {
        return;
      }
      peer.renderer!.srcObject = event.streams.isNotEmpty
          ? event.streams.first
          : (await _streamOf(event.track));
      peer.camOn = true;
      final member = _members[peer.id];
      if (member != null) {
        member.camOn = true;
        member.renderer = peer.renderer;
      }
      notifyListeners();
    };

    pc.onConnectionState = (state) {
      switch (state) {
        case RTCPeerConnectionState.RTCPeerConnectionStateConnected:
          peer.online = true;
          peer.iceRestarts = 0;
          _member(peer.id, peer.name).online = true;
          _refreshPhase();
        case RTCPeerConnectionState.RTCPeerConnectionStateConnecting:
          _refreshPhase();
        case RTCPeerConnectionState.RTCPeerConnectionStateDisconnected:
          peer.online = false;
          _member(peer.id, peer.name).online = false;
          _retryPeer(peer);
          _refreshPhase();
        case RTCPeerConnectionState.RTCPeerConnectionStateFailed:
          peer.online = false;
          _member(peer.id, peer.name).online = false;
          _retryPeer(peer);
          _refreshPhase();
        case RTCPeerConnectionState.RTCPeerConnectionStateClosed:
          peer.online = false;
          _refreshPhase();
        default:
          break;
      }
    };

    peer.pc = pc;
  }

  Future<MediaStream> _streamOf(MediaStreamTrack track) async {
    final stream = await createLocalMediaStream('remote-${track.id}');
    await stream.addTrack(track);
    return stream;
  }

  Future<void> _offer(String id) async {
    final peer = await _peerFor(id, _members[id]?.name);
    if (peer.sentOffer || peer.pc == null) return;
    final offer = await peer.pc!.createOffer();
    await peer.pc!.setLocalDescription(offer);
    peer.sentOffer = true;
    _send({'t': 'offer', 'to': id, 'sdp': offer.sdp, 'type': offer.type, 'name': selfName});
    _refreshPhase();
  }

  Future<void> _acceptOffer(String id, Map<String, dynamic> message) async {
    final sdp = message['sdp'] as String?;
    if (sdp == null) return;
    final peer = await _peerFor(id, message['name'] as String?);
    if (peer.sentOffer) return; // the lower id keeps its own offer
    await peer.pc!.setRemoteDescription(RTCSessionDescription(sdp, 'offer'));
    peer.gotRemote = true;
    await _flushCandidates(peer);
    final answer = await peer.pc!.createAnswer();
    await peer.pc!.setLocalDescription(answer);
    _send({'t': 'answer', 'to': id, 'sdp': answer.sdp, 'type': answer.type});
    _refreshPhase();
  }

  Future<void> _acceptAnswer(String id, Map<String, dynamic> message) async {
    final sdp = message['sdp'] as String?;
    final peer = _peers[id];
    if (sdp == null || peer?.pc == null || !peer!.sentOffer) return;
    await peer.pc!.setRemoteDescription(RTCSessionDescription(sdp, 'answer'));
    peer.gotRemote = true;
    await _flushCandidates(peer);
  }

  Future<void> _acceptCandidate(String id, Map<String, dynamic> message) async {
    final raw = message['c'];
    if (raw is! Map) return;
    final candidate = Map<String, dynamic>.from(raw);
    final peer = await _peerFor(id, _members[id]?.name);
    if (!peer.gotRemote) {
      peer.earlyCandidates.add(candidate);
      return;
    }
    await peer.pc?.addCandidate(RTCIceCandidate(
      candidate['candidate'] as String?,
      candidate['sdpMid'] as String?,
      (candidate['sdpMLineIndex'] as num?)?.toInt(),
    ));
  }

  Future<void> _flushCandidates(_Peer peer) async {
    final pc = peer.pc;
    if (pc == null) return;
    final waiting = List<Map<String, dynamic>>.from(peer.earlyCandidates);
    peer.earlyCandidates.clear();
    for (final candidate in waiting) {
      await pc.addCandidate(RTCIceCandidate(
        candidate['candidate'] as String?,
        candidate['sdpMid'] as String?,
        (candidate['sdpMLineIndex'] as num?)?.toInt(),
      ));
    }
  }

  /// A classmate whose connection broke gets one ICE restart, then the room
  /// says they dropped instead of pretending they are still there.
  void _retryPeer(_Peer peer) {
    if (peer.iceRestarts >= 1) {
      peer.online = false;
      return;
    }
    peer.iceRestarts++;
    Timer(const Duration(seconds: 3), () {
      if (_disposed || peer.pc == null) return;
      peer.pc!.restartIce();
      if (selfId.compareTo(peer.id) < 0) {
        peer.sentOffer = false;
        _offer(peer.id);
      }
    });
  }

  Future<void> _dropPeer(String id, {bool announce = true}) async {
    final peer = _peers.remove(id);
    _members.remove(id);
    if (peer != null) {
      if (announce) _send({'t': 'bye', 'to': id});
      await peer.pc?.close();
      peer.renderer?.srcObject = null;
      peer.renderer?.dispose();
    }
    notifyListeners();
    _refreshPhase();
  }

  void _refreshPhase() {
    if (_disposed) return;
    if (phase == CallPhase.failed || phase == CallPhase.ended) return;
    if (connectedCount > 0) {
      _set(CallPhase.live);
    } else if (_peers.isNotEmpty) {
      _set(CallPhase.connecting);
    } else {
      _set(CallPhase.waiting);
    }
  }

  // ---------------------------------------------------------------- controls

  void toggleMic() {
    final track = _mic;
    if (track == null) return;
    track.enabled = !track.enabled;
    micOn = track.enabled;
    final me = _members[selfId];
    if (me != null) me.micOn = micOn;
    _send({'t': 'state', 'mic': micOn, 'cam': camOn});
    notifyListeners();
  }

  /// Turns the camera on for this person only, and only when they ask.
  Future<void> toggleCamera() async {
    if (_cam != null) {
      await _stopCamera();
      return;
    }
    try {
      _camStream = await navigator.mediaDevices.getUserMedia({
        'audio': false,
        'video': {
          'facingMode': 'user',
          'width': 640,
          'height': 480,
          'frameRate': 20,
        },
      });
      final tracks = _camStream!.getVideoTracks();
      if (tracks.isEmpty) {
        _fail('مفيش كاميرا متاحة على الجهاز.');
        return;
      }
      _cam = tracks.first;
      for (final peer in _peers.values) {
        await peer.videoSender?.replaceTrack(_cam);
      }
      camOn = true;
      final me = _members[selfId];
      if (me != null) me.camOn = true;
      problem = null;
      _send({'t': 'state', 'mic': micOn, 'cam': camOn});
    } on PlatformException catch (e) {
      final denied = e.code == 'permissionDenied' ||
          (e.message ?? '').toLowerCase().contains('permission');
      _fail(denied
          ? 'الكاميرا محتاجة إذن. افتح إعدادات التطبيق واسمح بيها لو حبيت تشغلها.'
          : 'مش قادرين نشغل الكاميرا (${e.code}).');
    } catch (_) {
      _fail('مش قادرين نشغل الكاميرا.');
    }
    notifyListeners();
  }

  Future<void> _stopCamera() async {
    for (final peer in _peers.values) {
      await peer.videoSender?.replaceTrack(null);
    }
    await _cam?.stop();
    _cam = null;
    _camStream = null;
    camOn = false;
    final me = _members[selfId];
    if (me != null) me.camOn = false;
    _send({'t': 'state', 'mic': micOn, 'cam': camOn});
    notifyListeners();
  }

  Future<void> flipCamera() async {
    final track = _cam;
    if (track == null) return;
    await Helper.switchCamera(track);
    notifyListeners();
  }

  Future<void> toggleSpeaker() async {
    speakerOn = !speakerOn;
    try {
      await Helper.setSpeakerphoneOn(speakerOn);
    } catch (_) {
      // Desktop and web have no earpiece to route to.
    }
    notifyListeners();
  }

  Future<void> retry() async {
    problem = null;
    if (_mic == null) await _startMic();
    _send({'t': 'join', 'name': selfName, 'mic': micOn, 'cam': camOn});
    for (final peer in _peers.values) {
      if (peer.pc != null && !peer.online) {
        peer.iceRestarts = 0;
        peer.pc!.restartIce();
        if (selfId.compareTo(peer.id) < 0) {
          peer.sentOffer = false;
          await _offer(peer.id);
        }
      }
    }
    _set(phase == CallPhase.failed ? CallPhase.waiting : phase);
    notifyListeners();
  }

  /// Leaves the room for everybody, and leaves the lesson screen (and the
  /// board) exactly where it is.
  Future<void> hangUp() async {
    _send({'t': 'bye'});
    for (final id in _peers.keys.toList()) {
      await _dropPeer(id, announce: false);
    }
    await _mic?.stop();
    _mic = null;
    _micStream = null;
    await _stopCamera();
    _set(CallPhase.ended);
  }

  void _set(CallPhase next) {
    if (_disposed) return;
    phase = next;
    notifyListeners();
  }

  void _fail(String message) {
    if (_disposed) return;
    problem = message;
    phase = CallPhase.failed;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _send({'t': 'bye'});
    final channel = _channel;
    if (channel != null) db.removeChannel(channel);
    for (final peer in _peers.values) {
      peer.pc?.close();
      peer.renderer?.dispose();
    }
    _peers.clear();
    _mic?.stop();
    _cam?.stop();
    super.dispose();
  }
}

/// The room as the lesson screen draws it: one tile per person, the camera only
/// where somebody turned theirs on.
class LiveCallPanel extends StatelessWidget {
  const LiveCallPanel({super.key, required this.controller});

  final LiveCallController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final people = c.members;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (people.any((m) => m.camOn))
          SizedBox(
            height: 150,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: people.where((m) => m.camOn).length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final withCam = people.where((m) => m.camOn).toList()[index];
                return _VideoTile(member: withCam);
              },
            ),
          ),
        if (people.any((m) => m.camOn)) const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [for (final m in people) _PersonChip(member: m)],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            _RoundButton(
              icon: c.micOn ? Icons.mic : Icons.mic_off,
              tooltip: c.micOn ? 'كتم الصوت' : 'تشغيل الصوت',
              on: c.micOn,
              onTap: c.toggleMic,
            ),
            _RoundButton(
              icon: c.camOn ? Icons.videocam : Icons.videocam_off,
              tooltip: c.camOn ? 'إيقاف الكاميرا' : 'تشغيل الكاميرا',
              on: c.camOn,
              onTap: () => c.toggleCamera(),
            ),
            if (c.camOn)
              _RoundButton(
                icon: Icons.cameraswitch_outlined,
                tooltip: 'تبديل الكاميرا',
                on: true,
                onTap: () => c.flipCamera(),
              ),
            _RoundButton(
              icon: c.speakerOn ? Icons.volume_up : Icons.volume_down,
              tooltip: c.speakerOn ? 'السماعة' : 'سماعة الأذن',
              on: c.speakerOn,
              onTap: () => c.toggleSpeaker(),
            ),
            const Spacer(),
            if (c.phase == CallPhase.failed || c.phase == CallPhase.ended)
              TextButton.icon(
                onPressed: c.retry,
                icon: const Icon(Icons.refresh),
                label: const Text('ادخل تاني'),
              )
            else
              TextButton.icon(
                onPressed: c.hangUp,
                icon: const Icon(Icons.call_end, color: AppColors.danger),
                label: const Text('خروج', style: TextStyle(color: AppColors.danger)),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            _statusLine(c),
            style: const TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.6),
          ),
        ),
        if (c.problem != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              c.problem!,
              style: const TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.6),
            ),
          ),
      ],
    );
  }

  String _statusLine(LiveCallController c) {
    final others = c.members.where((m) => !m.isMe).length;
    return switch (c.phase) {
      CallPhase.starting => 'بنفتح الميكروفون…',
      CallPhase.waiting => 'مستنيين باقي المجموعة تدخل. السبورة شغالة عادي.',
      CallPhase.connecting => 'بيتم الاتصال بـ $others مشارك…',
      CallPhase.live => 'متصل — $others مشارك معاك في الحصة',
      CallPhase.failed => 'الصوت مش شغال',
      CallPhase.ended => 'خرجت من الحصة الصوتية',
      CallPhase.idle => '',
    };
  }
}

class _VideoTile extends StatelessWidget {
  const _VideoTile({required this.member});
  final CallMember member;

  @override
  Widget build(BuildContext context) {
    final renderer = member.renderer;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 110,
        color: const Color(0xFF10201C),
        child: renderer == null
            ? const Center(child: Icon(Icons.videocam, color: Colors.white38))
            : RTCVideoView(
                renderer,
                mirror: member.isMe,
                objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
              ),
      ),
    );
  }
}

class _PersonChip extends StatelessWidget {
  const _PersonChip({required this.member});
  final CallMember member;

  @override
  Widget build(BuildContext context) {
    final online = member.online;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: online ? const Color(0xFFE7F0EE) : const Color(0xFFEEF1EE),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            member.micOn ? Icons.mic : Icons.mic_off,
            size: 14,
            color: member.micOn ? AppColors.primary : AppColors.muted,
          ),
          const SizedBox(width: 5),
          Text(
            member.isMe ? '${member.name} (إنت)' : member.name,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: online ? AppColors.primary : AppColors.muted,
            ),
          ),
          if (!online) ...[
            const SizedBox(width: 4),
            const Icon(Icons.cloud_off, size: 13, color: AppColors.muted),
          ],
        ],
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.tooltip,
    required this.on,
    required this.onTap,
  });
  final IconData icon;
  final String tooltip;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: onTap,
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: on ? const Color(0xFFE7F0EE) : const Color(0xFFFDE7E5),
            ),
            child: Icon(icon, size: 20, color: on ? AppColors.primary : AppColors.danger),
          ),
        ),
      ),
    );
  }
}
