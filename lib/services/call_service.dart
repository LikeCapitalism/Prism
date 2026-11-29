import 'dart:async';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:matrix/matrix.dart';
import 'package:webrtc_interface/webrtc_interface.dart' as wi;

import '../calls/call_screen.dart';
import '../state/app_state.dart';

class CallService implements WebRTCDelegate {
  CallService(this.state);

  final AppState state;
  final Map<Client, VoIP> _voips = {};
  CallSession? _active;
  Timer? _ringer;

  static const _fallbackIce = [
    {
      'urls': ['stun:turn.matrix.org'],
    },
  ];

  Future<void> prepareAudio({required bool video}) async {
    try {
      if (Platform.isIOS) {
        await rtc.Helper.setAppleAudioConfiguration(
          rtc.AppleAudioConfiguration(
            appleAudioCategory: rtc.AppleAudioCategory.playAndRecord,
            appleAudioCategoryOptions: {
              rtc.AppleAudioCategoryOption.allowBluetooth,
              if (video) rtc.AppleAudioCategoryOption.defaultToSpeaker,
            },
            appleAudioMode: video
                ? rtc.AppleAudioMode.videoChat
                : rtc.AppleAudioMode.voiceChat,
          ),
        );
      } else if (Platform.isAndroid) {
        await rtc.Helper.setAndroidAudioConfiguration(
          rtc.AndroidAudioConfiguration.communication,
        );
      }
    } catch (e) {
      Logs().w('Could not configure call audio', e);
    }
  }

  void attach(Client client) {
    _voips.putIfAbsent(client, () => VoIP(client, this));
  }

  void detach(Client client) {
    _voips.remove(client);
  }

  bool get busy => _active != null;

  Future<void> start(Room room, CallType type) async {
    final voip = _voips[room.client];
    final partner = room.directChatMatrixID;
    if (voip == null || partner == null || busy) return;
    try {
      await prepareAudio(video: type == CallType.kVideo);
      final session = await voip.inviteToCall(room, type, userId: partner);
      _active = session;
      _open(session);
    } catch (e) {
      _active = null;
      final navigator = state.navigatorKey.currentContext;
      if (navigator == null || !navigator.mounted) return;
      await showCupertinoDialog<void>(
        context: navigator,
        builder: (dialog) => CupertinoAlertDialog(
          title: const Text('Couldn’t start the call'),
          content: Text(
            e.toString().contains('Permission')
                ? 'Allow Prism to use the microphone and camera.'
                : e.toString(),
          ),
          actions: [
            CupertinoDialogAction(
              isDefaultAction: true,
              onPressed: () => Navigator.pop(dialog),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
  }

  void _open(CallSession session) {
    final navigator = state.navigatorKey.currentState;
    if (navigator == null) return;
    navigator.push(
      CupertinoPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => CallScreen(session: session),
      ),
    );
  }

  @override
  wi.MediaDevices get mediaDevices => rtc.navigator.mediaDevices;

  @override
  Future<wi.RTCPeerConnection> createPeerConnection(
    Map<String, dynamic> configuration, [
    Map<String, dynamic> constraints = const {},
  ]) {
    final servers = configuration['iceServers'];
    final config = {
      ...configuration,
      if (servers is! List || servers.isEmpty) 'iceServers': _fallbackIce,
    };
    return rtc.createPeerConnection(config, constraints);
  }

  @override
  Future<void> playRingtone() async {
    _ringer?.cancel();
    void ring() {
      HapticFeedback.heavyImpact();
      SystemSound.play(SystemSoundType.alert);
    }

    ring();
    _ringer = Timer.periodic(const Duration(seconds: 2), (_) => ring());
  }

  @override
  Future<void> stopRingtone() async {
    _ringer?.cancel();
    _ringer = null;
  }

  @override
  Future<void> registerListeners(CallSession session) async {}

  @override
  Future<void> handleNewCall(CallSession session) async {
    _active = session;
    await prepareAudio(video: session.type == CallType.kVideo);
    final client = session.room.client;
    if (client != state.client) await state.switchTo(client);
    _open(session);
  }

  @override
  Future<void> handleCallEnded(CallSession session) async {
    if (identical(_active, session)) _active = null;
    await stopRingtone();
  }

  @override
  Future<void> handleMissedCall(CallSession session) async {
    if (identical(_active, session)) _active = null;
    await stopRingtone();
    await state.notifications?.showMissedCall(session);
  }

  @override
  Future<void> handleNewGroupCall(GroupCallSession groupCall) async {}

  @override
  Future<void> handleGroupCallEnded(GroupCallSession groupCall) async {}

  @override
  bool get isWeb => false;

  @override
  bool get canHandleNewCall => _active == null;

  @override
  EncryptionKeyProvider? get keyProvider => null;
}
