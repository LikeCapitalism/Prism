import 'dart:async';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:matrix/matrix.dart';

import '../state/app_state.dart';
import '../utils/format.dart';

class NotificationService with WidgetsBindingObserver {
  NotificationService(this.state);

  final AppState state;
  final _plugin = FlutterLocalNotificationsPlugin();
  StreamSubscription<Event>? _subscription;
  AppLifecycleState _lifecycle = AppLifecycleState.resumed;
  bool _ready = false;

  static const _channelId = 'messages';
  static const _askedKey = 'notifications_asked';

  bool get _foreground => _lifecycle == AppLifecycleState.resumed;

  Future<void> start() async {
    WidgetsBinding.instance.addObserver(this);
    try {
      await _plugin.initialize(
        settings: InitializationSettings(
          android: const AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: const DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
          macOS: const DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
          linux: LinuxInitializationSettings(
            defaultActionName: 'Open',
            defaultIcon: AssetsLinuxIcon('assets/branding/icon.png'),
          ),
          windows: const WindowsInitializationSettings(
            appName: 'Prism',
            appUserModelId: 'LikeCapitalism.Prism',
            guid: '75bd9877-a8c8-43cd-995b-51eef4168a57',
          ),
        ),
        onDidReceiveNotificationResponse: _onTap,
      );
      _ready = true;
      final launch = await _plugin.getNotificationAppLaunchDetails();
      final payload = launch?.notificationResponse?.payload;
      if (launch?.didNotificationLaunchApp == true && payload != null) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => state.openRoom(payload),
        );
      }
    } catch (e) {
      Logs().w('Notifications unavailable', e);
    }
    _subscription = state.client.onNotification.stream.listen(_handle);
  }

  void _onTap(NotificationResponse response) {
    final payload = response.payload;
    if (payload != null && payload.isNotEmpty) state.openRoom(payload);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lifecycle = state;
  }

  Future<bool> requestPermission() async {
    if (!_ready) return false;
    await state.prefs.setBool(_askedKey, true);
    if (Platform.isIOS) {
      return await _plugin
              .resolvePlatformSpecificImplementation<
                IOSFlutterLocalNotificationsPlugin
              >()
              ?.requestPermissions(alert: true, badge: true, sound: true) ??
          false;
    }
    if (Platform.isMacOS) {
      return await _plugin
              .resolvePlatformSpecificImplementation<
                MacOSFlutterLocalNotificationsPlugin
              >()
              ?.requestPermissions(alert: true, badge: true, sound: true) ??
          false;
    }
    if (Platform.isAndroid) {
      return await _plugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >()
              ?.requestNotificationsPermission() ??
          false;
    }
    return true;
  }

  Future<void> askOnce() async {
    if (!state.notificationsEnabled) return;
    if (state.prefs.getBool(_askedKey) ?? false) return;
    await requestPermission();
  }

  int _idFor(String roomId) => roomId.hashCode & 0x7fffffff;

  Future<void> clearRoom(String roomId) async {
    if (!_ready) return;
    try {
      await _plugin.cancel(id: _idFor(roomId));
    } catch (_) {}
  }

  Future<void> _handle(Event event) async {
    if (!_ready || !state.notificationsEnabled) return;
    final room = event.room;
    if (_foreground && state.activeRoomId == room.id) return;

    var shown = event;
    final encryption = state.client.encryption;
    if (shown.type == EventTypes.Encrypted && encryption != null) {
      try {
        shown = await encryption.decryptRoomEvent(shown);
      } catch (_) {}
    }

    final roomName = room.getLocalizedDisplayname(PrismFormat.i18n);
    final sender = shown.senderFromMemoryOrFallback.calcDisplayname();
    final String title;
    final String body;
    if (shown.type == EventTypes.RoomMember) {
      title = 'New invite';
      body = '$sender invited you to $roomName';
    } else {
      final text = shown.type == EventTypes.Encrypted
          ? 'New encrypted message'
          : PrismFormat.snippet(shown);
      title = room.isDirectChat ? sender : roomName;
      body = room.isDirectChat ? text : '$sender: $text';
    }

    try {
      await _plugin.show(
        id: _idFor(room.id),
        title: title,
        body: body,
        payload: room.id,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            'Messages',
            channelDescription: 'New messages and invites',
            importance: Importance.high,
            priority: Priority.high,
            groupKey: room.id,
            category: AndroidNotificationCategory.message,
          ),
          iOS: DarwinNotificationDetails(threadIdentifier: room.id),
          macOS: DarwinNotificationDetails(threadIdentifier: room.id),
          linux: const LinuxNotificationDetails(),
          windows: const WindowsNotificationDetails(),
        ),
      );
    } catch (e) {
      Logs().w('Could not show notification', e);
    }
  }

  Future<void> dispose() async {
    WidgetsBinding.instance.removeObserver(this);
    await _subscription?.cancel();
  }
}
