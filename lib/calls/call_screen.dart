import 'dart:async';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:matrix/matrix.dart';

import '../utils/format.dart';
import '../widgets/avatar.dart';

class CallScreen extends StatefulWidget {
  const CallScreen({super.key, required this.session});

  final CallSession session;

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  final _remote = rtc.RTCVideoRenderer();
  final _local = rtc.RTCVideoRenderer();
  final _subs = <StreamSubscription<Object?>>[];
  Timer? _ticker;
  DateTime? _connectedAt;
  bool _speaker = false;
  bool _closing = false;
  bool _stuck = false;
  Timer? _watchdog;

  CallSession get call => widget.session;

  bool get _mobile => Platform.isIOS || Platform.isAndroid;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await _remote.initialize();
    await _local.initialize();
    _bindStreams();
    _subs.addAll([
      call.onCallStateChanged.stream.listen(_onState),
      call.onCallStreamsChanged.stream.listen((_) => _bindStreams()),
      call.onStreamAdd.stream.listen((_) => _bindStreams()),
      call.onStreamRemoved.stream.listen((_) => _bindStreams()),
    ]);
    _onState(call.state);
    _armWatchdog();
    if (_mobile && call.type == CallType.kVideo) {
      _setSpeaker(true);
    }
  }

  void _bindStreams() {
    if (!mounted) return;
    setState(() {
      _remote.srcObject = call.remoteUserMediaStream?.stream;
      _local.srcObject = call.localUserMediaStream?.stream;
    });
  }

  void _armWatchdog() {
    _watchdog?.cancel();
    _watchdog = Timer(const Duration(seconds: 20), () {
      if (!mounted) return;
      final waiting =
          call.state == CallState.kConnecting ||
          call.state == CallState.kCreateAnswer ||
          call.state == CallState.kCreateOffer;
      if (waiting) setState(() => _stuck = true);
    });
  }

  Future<void> _safely(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      Logs().w('Call action failed', e);
    }
    if (mounted) setState(() {});
  }

  void _onState(CallState state) {
    if (!mounted) return;
    if (state == CallState.kConnecting || state == CallState.kCreateAnswer) {
      _armWatchdog();
    }
    if (state == CallState.kConnected && _connectedAt == null) {
      _watchdog?.cancel();
      _stuck = false;
      _connectedAt = DateTime.now();
      HapticFeedback.mediumImpact();
      _ticker = Timer.periodic(
        const Duration(seconds: 1),
        (_) => setState(() {}),
      );
    }
    if (state == CallState.kEnded) {
      _ticker?.cancel();
      _closeSoon();
    }
    setState(() {});
  }

  void _closeSoon({bool immediately = false}) {
    if (_closing) return;
    _closing = true;
    Future<void>.delayed(Duration(milliseconds: immediately ? 300 : 1200), () {
      if (mounted) Navigator.of(context).maybePop();
    });
  }

  Future<void> _setSpeaker(bool on) async {
    try {
      await rtc.Helper.setSpeakerphoneOn(on);
      if (mounted) setState(() => _speaker = on);
    } catch (_) {}
  }

  Future<void> _switchCamera() async {
    final tracks = call.localUserMediaStream?.stream?.getVideoTracks();
    if (tracks == null || tracks.isEmpty) return;
    await rtc.Helper.switchCamera(tracks.first);
  }

  Future<void> _hangup() async {
    HapticFeedback.mediumImpact();
    final state = call.state;
    if (state != CallState.kEnded && state != CallState.kEnding) {
      try {
        if (state == CallState.kRinging && !call.isOutgoing) {
          await call.reject();
        } else {
          await call.hangup(reason: CallErrorCode.userHangup);
        }
      } catch (e) {
        Logs().w('Hang up failed', e);
      }
    }
    _closing = false;
    _closeSoon(immediately: true);
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _watchdog?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    _remote.dispose();
    _local.dispose();
    if (_speaker) rtc.Helper.setSpeakerphoneOn(false).catchError((_) {});
    super.dispose();
  }

  String get _status {
    final video = call.type == CallType.kVideo;
    switch (call.state) {
      case CallState.kRinging:
        return call.isOutgoing
            ? 'Ringing…'
            : 'Incoming ${video ? 'video' : 'voice'} call';
      case CallState.kFledgling:
      case CallState.kInviteSent:
      case CallState.kWaitLocalMedia:
      case CallState.kCreateOffer:
        return 'Calling…';
      case CallState.kCreateAnswer:
      case CallState.kConnecting:
        return _stuck ? 'Can’t connect' : 'Connecting…';
      case CallState.kConnected:
        final since = _connectedAt;
        if (since == null) return 'Connected';
        final d = DateTime.now().difference(since);
        final minutes = d.inMinutes.toString().padLeft(2, '0');
        final seconds = (d.inSeconds % 60).toString().padLeft(2, '0');
        return d.inHours > 0
            ? '${d.inHours}:$minutes:$seconds'
            : '$minutes:$seconds';
      case CallState.kEnding:
      case CallState.kEnded:
        return 'Call ended';
    }
  }

  @override
  Widget build(BuildContext context) {
    final room = call.room;
    final name = room.getLocalizedDisplayname(PrismFormat.i18n);
    final incoming = call.state == CallState.kRinging && !call.isOutgoing;
    final video = call.type == CallType.kVideo;
    final remoteVideo =
        video &&
        call.remoteUserMediaStream != null &&
        !(call.remoteUserMediaStream!.isVideoMuted());
    final localVideo =
        video && call.localUserMediaStream != null && !call.isLocalVideoMuted;

    return CupertinoPageScaffold(
      backgroundColor: const Color(0xFF000000),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (remoteVideo)
            Positioned.fill(
              child: rtc.RTCVideoView(
                _remote,
                objectFit: rtc.RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
              ),
            )
          else
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFF2C2C2E), Color(0xFF000000)],
                  ),
                ),
              ),
            ),
          SafeArea(
            child: Column(
              children: [
                const SizedBox(height: 40),
                if (!remoteVideo) ...[
                  PrismAvatar(
                    name: name,
                    mxc: room.avatar,
                    client: room.client,
                    size: 120,
                  ),
                  const SizedBox(height: 20),
                ],
                Text(
                  name,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFFFFFFF),
                    shadows: [Shadow(blurRadius: 8, color: Color(0x88000000))],
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _status,
                  style: const TextStyle(
                    fontSize: 17,
                    color: Color(0xCCFFFFFF),
                    fontFeatures: [FontFeature.tabularFigures()],
                    shadows: [Shadow(blurRadius: 8, color: Color(0x88000000))],
                  ),
                ),
                if (_stuck)
                  const Padding(
                    padding: EdgeInsets.fromLTRB(32, 16, 32, 0),
                    child: Text(
                      'The two devices can’t reach each other. This usually means the server has no TURN relay set up.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14, color: Color(0x99FFFFFF)),
                    ),
                  ),
                const Spacer(),
                if (incoming)
                  _IncomingControls(
                    video: video,
                    onDecline: _hangup,
                    onAccept: () {
                      HapticFeedback.mediumImpact();
                      _safely(call.answer);
                    },
                  )
                else
                  _ActiveControls(
                    mediaReady: call.localUserMediaStream != null,
                    muted: call.isMicrophoneMuted,
                    speaker: _speaker,
                    video: video,
                    cameraOff: call.isLocalVideoMuted,
                    showSpeaker: _mobile,
                    showSwitch: _mobile && video,
                    onMute: () => _safely(
                      () => call.setMicrophoneMuted(!call.isMicrophoneMuted),
                    ),
                    onSpeaker: () => _setSpeaker(!_speaker),
                    onCamera: () => _safely(
                      () => call.setLocalVideoMuted(!call.isLocalVideoMuted),
                    ),
                    onSwitch: () => _safely(_switchCamera),
                    onHangup: _hangup,
                  ),
                const SizedBox(height: 40),
              ],
            ),
          ),
          if (localVideo)
            Positioned(
              top: MediaQuery.paddingOf(context).top + 16,
              right: 16,
              width: 110,
              height: 160,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: rtc.RTCVideoView(
                  _local,
                  mirror: true,
                  objectFit:
                      rtc.RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.color,
    this.enabled = true,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool enabled;
  final bool active;
  final Color? color;

  static const size = 70.0;

  @override
  Widget build(BuildContext context) {
    final fill =
        color ?? (active ? const Color(0xFFFFFFFF) : const Color(0x40FFFFFF));
    final iconColor = color != null
        ? const Color(0xFFFFFFFF)
        : active
        ? const Color(0xFF000000)
        : const Color(0xFFFFFFFF);
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onTap : null,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 150),
          opacity: enabled ? 1 : 0.4,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: size,
                height: size,
                decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
                child: Icon(icon, color: iconColor, size: size * 0.42),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                style: const TextStyle(fontSize: 13, color: Color(0xFFFFFFFF)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _IncomingControls extends StatelessWidget {
  const _IncomingControls({
    required this.video,
    required this.onDecline,
    required this.onAccept,
  });

  final bool video;
  final VoidCallback onDecline;
  final VoidCallback onAccept;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _RoundButton(
          icon: CupertinoIcons.phone_down_fill,
          label: 'Decline',
          color: const Color(0xFFFF3B30),
          onTap: onDecline,
        ),
        _RoundButton(
          icon: video
              ? CupertinoIcons.video_camera_solid
              : CupertinoIcons.phone_fill,
          label: 'Accept',
          color: const Color(0xFF34C759),
          onTap: onAccept,
        ),
      ],
    );
  }
}

class _ActiveControls extends StatelessWidget {
  const _ActiveControls({
    required this.mediaReady,
    required this.muted,
    required this.speaker,
    required this.video,
    required this.cameraOff,
    required this.showSpeaker,
    required this.showSwitch,
    required this.onMute,
    required this.onSpeaker,
    required this.onCamera,
    required this.onSwitch,
    required this.onHangup,
  });

  final bool mediaReady;
  final bool muted;
  final bool speaker;
  final bool video;
  final bool cameraOff;
  final bool showSpeaker;
  final bool showSwitch;
  final VoidCallback onMute;
  final VoidCallback onSpeaker;
  final VoidCallback onCamera;
  final VoidCallback onSwitch;
  final VoidCallback onHangup;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 24,
          runSpacing: 20,
          children: [
            _RoundButton(
              icon: muted
                  ? CupertinoIcons.mic_slash_fill
                  : CupertinoIcons.mic_fill,
              label: muted ? 'Unmute' : 'Mute',
              active: muted,
              enabled: mediaReady,
              onTap: onMute,
            ),
            if (showSpeaker)
              _RoundButton(
                icon: CupertinoIcons.speaker_3_fill,
                label: 'Speaker',
                active: speaker,
                onTap: onSpeaker,
              ),
            if (video)
              _RoundButton(
                icon: cameraOff
                    ? CupertinoIcons.video_camera
                    : CupertinoIcons.video_camera_solid,
                label: cameraOff ? 'Camera On' : 'Camera Off',
                active: cameraOff,
                enabled: mediaReady,
                onTap: onCamera,
              ),
            if (showSwitch)
              _RoundButton(
                icon: CupertinoIcons.camera_rotate_fill,
                label: 'Flip',
                enabled: mediaReady,
                onTap: onSwitch,
              ),
          ],
        ),
        const SizedBox(height: 28),
        _RoundButton(
          icon: CupertinoIcons.phone_down_fill,
          label: 'End',
          color: const Color(0xFFFF3B30),
          onTap: onHangup,
        ),
      ],
    );
  }
}
