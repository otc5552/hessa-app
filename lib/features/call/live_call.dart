import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/strings.dart';

/// The live lesson call: real two-way audio and video between the teacher and
/// the student in one session.
///
/// The media is peer to peer over WebRTC. The signalling rides the same realtime
/// channel the whiteboard uses, named after the session id, so a lesson needs no
/// extra server: whoever is in the room with that session id exchanges one
/// offer, one answer and a handful of ICE candidates, and then the two phones
/// talk directly.
///
/// The default configuration is STUN only. Two phones on ordinary home or mobile
/// networks find each other through STUN; a network that blocks that (a strict
/// carrier NAT, some school and office firewalls) needs a relay, which is a paid
/// service. When a relay is provisioned its address and credentials are passed
/// at build time (`--dart-define=HESSA_TURN_URL=...` and friends) and nothing
/// else in the app changes.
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

/// True when this build carries a relay. The lesson screen says so plainly
/// instead of leaving the user guessing why a call will not connect on a
/// network that needs one.
bool get relayConfigured => _turnUrl.isNotEmpty;

enum CallPhase {
  /// Nothing started yet.
  idle,

  /// Asking the camera and the microphone for permission.
  starting,

  /// Media is live, nobody else is in the room.
  waiting,

  /// The other side is in the room and we are exchanging the handshake.
  connecting,

  /// Both sides are connected and media is flowing.
  live,

  /// Something went wrong; [LiveCallController.problem] says what.
  failed,

  /// This side ended the call on purpose.
  ended,
}

class LiveCallController extends ChangeNotifier {
  LiveCallController({
    required this.db,
    required this.sessionId,
    required this.selfId,
    this.onPeerLeft,
  });

  final SupabaseClient db;
  final String sessionId;
  final String selfId;
  final VoidCallback? onPeerLeft;

  final localRenderer = RTCVideoRenderer();
  final remoteRenderer = RTCVideoRenderer();

  CallPhase phase = CallPhase.idle;
  String? problem;
  String? peerId;

  bool micOn = true;
  bool camOn = true;
  bool speakerOn = true;
  bool frontCamera = true;

  bool get hasLocalVideo => localRenderer.srcObject != null;
  bool get hasRemoteVideo => remoteRenderer.srcObject != null;

  RealtimeChannel? _channel;
  bool _joined = false;

  RTCPeerConnection? _pc;
  MediaStream? _stream;
  MediaStreamTrack? _mic;
  MediaStreamTrack? _cam;

  bool _sentOffer = false;
  bool _gotRemote = false;
  bool _disposed = false;
  bool _iOffer = false;

  Timer? _nudge;
  Timer? _takeover;
  int _iceRestarts = 0;

  final List<Map<String, dynamic>> _earlyCandidates = [];

  // ---------------------------------------------------------------- lifecycle

  Future<void> start() async {
    if (_disposed) return;
    _set(CallPhase.starting);
    await localRenderer.initialize();
    await remoteRenderer.initialize();
    await _openChannel();
    await _startMedia();
    // The other side may already be in the room and waiting for us; a hello is
    // how it learns there is somebody to talk to.
    _send({'t': 'hello'});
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
        _send({'t': 'hello'});
      } else if (status == RealtimeSubscribeStatus.channelError) {
        _fail('مش قادرين نوصل لغرفة الحصة. اتأكد من الإنترنت وجرب تاني.');
      }
    });
    _channel = channel;
  }

  Future<void> _startMedia() async {
    if (_stream != null) return;
    try {
      _stream = await navigator.mediaDevices.getUserMedia({
        'audio': {
          'echoCancellation': true,
          'noiseSuppression': true,
          'autoGainControl': true,
        },
        // A lesson is two faces and a voice, and the board carries the detail,
        // so the video stays modest: it is the whole data bill on a phone, and
        // every megabyte relayed is a megabyte paid for.
        'video': {
          'facingMode': frontCamera ? 'user' : 'environment',
          'width': 960,
          'height': 540,
          'frameRate': 24,
        },
      });
      final audio = _stream!.getAudioTracks();
      final video = _stream!.getVideoTracks();
      _mic = audio.isEmpty ? null : audio.first;
      _cam = video.isEmpty ? null : video.first;
      localRenderer.srcObject = _stream;
      // A lesson is held at arm's length, not against an ear.
      try {
        await Helper.setSpeakerphoneOn(speakerOn);
      } catch (_) {
        // No earpiece to route around on desktop and web.
      }
      micOn = _mic?.enabled ?? false;
      camOn = _cam?.enabled ?? false;
      if (_stream!.getVideoTracks().isEmpty) {
        problem = 'مفيش كاميرا متاحة على الجهاز، الصوت شغال.';
      }
      if (phase == CallPhase.starting) _set(CallPhase.waiting);
    } on PlatformException catch (e) {
      final denied = e.code == 'permissionDenied' ||
          e.code == 'PermissionDenied' ||
          (e.message ?? '').toLowerCase().contains('permission');
      _fail(denied
          ? 'المكالمة محتاجة إذن الكاميرا والميكروفون. افتح إعدادات التطبيق واسمح بيهم وجرب تاني.'
          : 'مش قادرين نشغل الكاميرا والميكروفون (${e.code}).');
    } catch (e) {
      _fail('مش قادرين نشغل الكاميرا والميكروفون.');
    }
    notifyListeners();
  }

  Future<RTCPeerConnection> _ensurePeer() async {
    final existing = _pc;
    if (existing != null) return existing;
    final pc = await createPeerConnection({
      'iceServers': iceServers(),
      'sdpSemantics': 'unified-plan',
      'bundlePolicy': 'max-bundle',
      'rtcpMuxPolicy': 'require',
    });

    final stream = _stream;
    if (stream != null) {
      for (final track in stream.getTracks()) {
        await pc.addTrack(track, stream);
      }
    }

    pc.onIceCandidate = (candidate) {
      if (candidate.candidate == null || candidate.candidate!.isEmpty) return;
      _send({'t': 'ice', 'c': candidate.toMap()});
    };
    pc.onTrack = (event) {
      if (event.streams.isNotEmpty) {
        remoteRenderer.srcObject = event.streams.first;
        notifyListeners();
      }
    };
    pc.onConnectionState = (state) {
      switch (state) {
        case RTCPeerConnectionState.RTCPeerConnectionStateConnected:
          _iceRestarts = 0;
          _set(CallPhase.live);
        case RTCPeerConnectionState.RTCPeerConnectionStateConnecting:
          _set(CallPhase.connecting);
        case RTCPeerConnectionState.RTCPeerConnectionStateDisconnected:
          _set(CallPhase.connecting, note: 'الاتصال ضعيف… بنحاول نرجعه.');
          _retryIce();
        case RTCPeerConnectionState.RTCPeerConnectionStateFailed:
          _retryIce();
        case RTCPeerConnectionState.RTCPeerConnectionStateClosed:
          break;
        default:
          break;
      }
    };

    _pc = pc;
    return pc;
  }

  void _retryIce() {
    final pc = _pc;
    if (pc == null) return;
    if (_iceRestarts >= 2) {
      _fail(relayConfigured
          ? 'الاتصال قطع ومش راجع. اقفل المكالمة وافتحها تاني.'
          : 'الشبكة دي مش بتسمح بالاتصال المباشر بين الجهازين. محتاجين سيرفر وسيط (relay) للحصة تكمل.');
      return;
    }
    _iceRestarts++;
    Timer(const Duration(seconds: 3), () {
      if (_disposed) return;
      pc.restartIce();
      if (_iOffer) _makeOffer();
    });
  }

  // ---------------------------------------------------------------- signalling

  void _send(Map<String, dynamic> message) {
    final channel = _channel;
    if (channel == null || !_joined) return;
    channel.sendBroadcastMessage(
      event: 'rtc',
      payload: {...message, 'from': selfId},
    );
  }

  Future<void> _onSignal(dynamic raw) async {
    if (_disposed || raw is! Map) return;
    final message = Map<String, dynamic>.from(raw);
    final from = message['from'] as String?;
    if (from == null || from == selfId) return;

    switch (message['t']) {
      case 'hello':
        if (peerId != null && peerId != from) return;
        // A hello that arrives after the call is up is a repeat (a reconnect of
        // the signalling channel), not a reason to tear the media down and
        // negotiate again.
        if (phase == CallPhase.live) return;
        peerId = from;
        await _startMedia();
        await _ensurePeer();
        // Both sides can see both ids, so both agree who knocks. The lower id
        // offers, which keeps one handshake in flight instead of two.
        _iOffer = selfId.compareTo(from) < 0;
        if (_iOffer) {
          if (!_sentOffer) await _makeOffer();
        } else {
          _armFallback();
        }
      case 'offer':
        if (peerId != null && peerId != from) return;
        peerId = from;
        await _startMedia();
        await _ensurePeer();
        await _acceptOffer(message);
      case 'answer':
        await _acceptAnswer(message);
      case 'ice':
        await _acceptCandidate(message);
      case 'bye':
        _peerLeft();
    }
    notifyListeners();
  }

  /// If the offer never arrives (a dropped broadcast), the waiting side asks
  /// again and then takes over, rather than sitting in silence forever.
  void _armFallback() {
    _nudge?.cancel();
    _takeover?.cancel();
    _nudge = Timer(const Duration(seconds: 6), () {
      if (_disposed || _gotRemote || _sentOffer) return;
      _send({'t': 'hello'});
    });
    _takeover = Timer(const Duration(seconds: 12), () {
      if (_disposed || _gotRemote || _sentOffer) return;
      _iOffer = true;
      _makeOffer();
    });
  }

  Future<void> _makeOffer() async {
    final pc = await _ensurePeer();
    if (_sentOffer) return;
    final offer = await pc.createOffer();
    await pc.setLocalDescription(offer);
    _sentOffer = true;
    _set(CallPhase.connecting);
    _send({'t': 'offer', 'sdp': offer.sdp, 'type': offer.type});
  }

  Future<void> _acceptOffer(Map<String, dynamic> message) async {
    final pc = await _ensurePeer();
    final sdp = message['sdp'] as String?;
    if (sdp == null) return;
    // Two offers crossing: the higher id gives way, the lower one keeps its own.
    if (_sentOffer && selfId.compareTo(peerId ?? '') < 0) return;
    if (_sentOffer) {
      _sentOffer = false;
      try {
        await pc.setLocalDescription(RTCSessionDescription('', 'rollback'));
      } catch (_) {
        // Not every build supports rollback; a fresh peer below covers it.
      }
    }
    await pc.setRemoteDescription(RTCSessionDescription(sdp, 'offer'));
    _gotRemote = true;
    await _flushCandidates();
    final answer = await pc.createAnswer();
    await pc.setLocalDescription(answer);
    _set(CallPhase.connecting);
    _send({'t': 'answer', 'sdp': answer.sdp, 'type': answer.type});
  }

  Future<void> _acceptAnswer(Map<String, dynamic> message) async {
    final pc = _pc;
    final sdp = message['sdp'] as String?;
    if (pc == null || sdp == null || !_sentOffer) return;
    await pc.setRemoteDescription(RTCSessionDescription(sdp, 'answer'));
    _gotRemote = true;
    await _flushCandidates();
  }

  Future<void> _acceptCandidate(Map<String, dynamic> message) async {
    final raw = message['c'];
    if (raw is! Map) return;
    final candidate = Map<String, dynamic>.from(raw);
    if (!_gotRemote) {
      _earlyCandidates.add(candidate);
      return;
    }
    final pc = _pc;
    if (pc == null) return;
    await pc.addCandidate(RTCIceCandidate(
      candidate['candidate'] as String?,
      candidate['sdpMid'] as String?,
      (candidate['sdpMLineIndex'] as num?)?.toInt(),
    ));
  }

  Future<void> _flushCandidates() async {
    final pc = _pc;
    if (pc == null) return;
    final waiting = List<Map<String, dynamic>>.from(_earlyCandidates);
    _earlyCandidates.clear();
    for (final candidate in waiting) {
      await pc.addCandidate(RTCIceCandidate(
        candidate['candidate'] as String?,
        candidate['sdpMid'] as String?,
        (candidate['sdpMLineIndex'] as num?)?.toInt(),
      ));
    }
  }

  void _peerLeft() {
    _teardownPeer();
    _sentOffer = false;
    _gotRemote = false;
    _iOffer = false;
    _iceRestarts = 0;
    remoteRenderer.srcObject = null;
    if (phase != CallPhase.ended) {
      _set(CallPhase.waiting, note: 'الطرف التاني قفل المكالمة.');
    }
    onPeerLeft?.call();
  }

  // ---------------------------------------------------------------- controls

  void toggleMic() {
    final track = _mic;
    if (track == null) return;
    track.enabled = !track.enabled;
    micOn = track.enabled;
    notifyListeners();
  }

  void toggleCamera() {
    final track = _cam;
    if (track == null) return;
    track.enabled = !track.enabled;
    camOn = track.enabled;
    notifyListeners();
  }

  Future<void> flipCamera() async {
    final track = _cam;
    if (track == null) return;
    await Helper.switchCamera(track);
    frontCamera = !frontCamera;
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
    _iceRestarts = 0;
    if (_stream == null) await _startMedia();
    _set(_stream == null ? CallPhase.failed : CallPhase.waiting);
    _send({'t': 'hello'});
  }

  /// Ends the call for both sides but leaves the lesson screen (and the board)
  /// exactly where it was.
  Future<void> hangUp() async {
    _send({'t': 'bye'});
    _set(CallPhase.ended);
    await _stopMedia();
    _teardownPeer();
    remoteRenderer.srcObject = null;
    notifyListeners();
  }

  Future<void> _stopMedia() async {
    for (final track in _stream?.getTracks() ?? const <MediaStreamTrack>[]) {
      await track.stop();
    }
    _stream = null;
    _mic = null;
    _cam = null;
    localRenderer.srcObject = null;
  }

  void _teardownPeer() {
    _pc?.close();
    _pc = null;
    _earlyCandidates.clear();
  }

  void _set(CallPhase next, {String? note}) {
    if (_disposed) return;
    phase = next;
    problem = note;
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
    _nudge?.cancel();
    _takeover?.cancel();
    _send({'t': 'bye'});
    final channel = _channel;
    if (channel != null) db.removeChannel(channel);
    _stopMedia();
    _teardownPeer();
    localRenderer.dispose();
    remoteRenderer.dispose();
    super.dispose();
  }
}

/// The video panel inside the lesson screen. The board sits below it, on the
/// same screen, and keeps working whether or not the call connects.
class LiveCallPanel extends StatelessWidget {
  const LiveCallPanel({super.key, required this.controller});

  final LiveCallController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: AspectRatio(
            aspectRatio: 3 / 4,
            child: Container(
              color: const Color(0xFF10201C),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (c.hasRemoteVideo)
                    RTCVideoView(
                      c.remoteRenderer,
                      objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                      mirror: false,
                    )
                  else
                    _Waiting(phase: c.phase, note: c.problem),
                  if (c.hasLocalVideo)
                    Positioned(
                      left: 10,
                      top: 10,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          width: 88,
                          height: 118,
                          color: Colors.black26,
                          child: RTCVideoView(
                            c.localRenderer,
                            mirror: true,
                            objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                          ),
                        ),
                      ),
                    ),
                  if (c.hasRemoteVideo && !c.camOn)
                    const Center(
                      child: Icon(Icons.videocam_off, color: Colors.white54, size: 44),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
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
              onTap: c.toggleCamera,
            ),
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
                label: const Text('ابدأ المكالمة'),
              )
            else
              TextButton.icon(
                onPressed: c.hangUp,
                icon: const Icon(Icons.call_end, color: AppColors.danger),
                label: const Text('إنهاء', style: TextStyle(color: AppColors.danger)),
              ),
          ],
        ),
        if (c.problem != null && c.phase != CallPhase.live)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              c.problem!,
              style: const TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.6),
            ),
          ),
      ],
    );
  }
}

class _Waiting extends StatelessWidget {
  const _Waiting({required this.phase, this.note});
  final CallPhase phase;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final (icon, text) = switch (phase) {
      CallPhase.starting => (Icons.videocam_outlined, 'بنفتح الكاميرا والميكروفون…'),
      CallPhase.waiting => (Icons.hourglass_empty, 'مستنيين الطرف التاني يدخل الحصة'),
      CallPhase.connecting => (Icons.sync, 'بيتم الاتصال…'),
      CallPhase.live => (Icons.check_circle_outline, 'متصل'),
      CallPhase.failed => (Icons.wifi_off, 'المكالمة مش شغالة'),
      CallPhase.ended => (Icons.call_end, 'المكالمة اتقفلت'),
      CallPhase.idle => (Icons.videocam_outlined, ''),
    };
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white70, size: 34),
            const SizedBox(height: 10),
            Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
            ),
            if (phase == CallPhase.connecting || phase == CallPhase.starting) ...[
              const SizedBox(height: 12),
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white70),
              ),
            ],
          ],
        ),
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
