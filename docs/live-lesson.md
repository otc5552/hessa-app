# Live lesson: the call and the board

The lesson screen (`lib/features/call/call_screen.dart`) is one room with two
things in it:

- **the call** (`lib/features/call/live_call.dart`): real two-way audio and video
  between the teacher and the student, peer to peer over WebRTC;
- **the board** (`lib/features/call/whiteboard.dart`): freehand drawing shared
  over a realtime channel.

Both are keyed by the lesson's session id. The board uses the channel
`whiteboard:<session id>`; the call signals over `call:<session id>`. Neither
needs a server of its own.

## How the call comes up

1. Each side opens the channel and says `hello`.
2. Both sides can see both user ids, so both agree on who knocks: the lower id
   sends the offer, the other waits. If the offer never arrives, the waiting
   side asks again after six seconds and takes over after twelve.
3. Offer, answer and ICE candidates are exchanged as broadcast messages. A
   candidate that arrives before the answer is held and added afterwards.
4. Once connected, the media is a direct DTLS/SRTP stream between the two
   phones. Nothing in it passes through Supabase.

If the connection drops, the app restarts ICE twice before it tells the user the
network will not allow a direct connection.

## Networks that need a relay

The default build uses public STUN servers only, which is enough when both sides
are on ordinary home or mobile networks: STUN tells each phone the address the
other one can reach.

It is not enough when a network blocks direct peer traffic - a strict carrier
NAT, a school or office firewall, some hotel and mobile networks. Those calls
need a TURN relay, which forwards the media and therefore costs money by the
gigabyte. The app handles this honestly: after two failed ICE restarts it says
the network does not allow a direct connection, and once a relay is configured
it says to retry instead.

A relay is added at build time, with no code change:

```
flutter build apk --debug \
  --dart-define=HESSA_TURN_URL=turn:turn.example.com:3478 \
  --dart-define=HESSA_TURN_USER=... \
  --dart-define=HESSA_TURN_CREDENTIAL=...
```

`iceServers()` in `live_call.dart` appends it to the STUN list. Cloudflare,
Twilio and Metered all hand out short-lived credentials from an API, so the
values above would come from a small function that mints them per lesson rather
than from a fixed string in the build.

## Cost of a relay

A lesson hour at 960x540/24 (video about 600-800 kbps, audio 32 kbps). When the
relay is in the path, both peers' streams go through it, so it carries roughly
1.3-1.6 Mbps for the hour: about 0.6-0.75 GB.

| Provider | Rate | One lesson hour | 1,000 lesson hours |
| --- | --- | --- | --- |
| Cloudflare Realtime TURN | $0.05/GB egress, 1 TB a month free | $0.03-0.04 | 570-750 GB, so $0 inside the free tier |
| Metered, Business plan | $199 for 500 GB, then $0.20/GB | $0.11-0.15 | $110-150 plus the plan |
| Twilio TURN, nearest region (Germany) | $0.40/GB | $0.23-0.30 | $230-300 |

Only calls that cannot connect directly use the relay, so this is the ceiling
where every single lesson needs one. Metered's free trial is 500 MB, which is
less than one lesson hour.

A self-hosted coturn on a small server is the other option: a 4-6 EUR a month
box with a few terabytes of traffic included makes the per-lesson cost
effectively zero, at the price of running and watching that server yourself.
