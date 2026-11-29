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
  final Map<Client, StreamSubscription<Event>> _subs = {};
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
        WidgetsBinding.instance.addPostFrameCallback((_) => _open(payload));
      }
    } catch (e) {
      Logs().w('Notifications unavailable', e);
    }
    for (final c in state.clients) {
      attach(c);
    }
  }

  void attach(Client c) {
    if (_subs.containsKey(c)) return;
    _subs[c] = c.onNotification.stream.listen((e) => _handle(c, e));
  }

  void detach(Client c) {
    _subs.remove(c)?.cancel();
  }

  void _open(String payload) {
    final split = payload.indexOf('|');
    if (split < 0) {
      state.openRoom(payload);
      return;
    }
    state.openRoomFor(
      payload.substring(0, split),
      payload.substring(split + 1),
    );
  }

  void _onTap(NotificationResponse response) {
    final payload = response.payload;
    if (payload != null && payload.isNotEmpty) _open(payload);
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

  Future<void> _handle(Client client, Event event) async {
    if (!_ready || !state.notificationsEnabled) return;
    final room = event.room;
    if (_foreground &&
        client == state.client &&
        state.activeRoomId == room.id) {
      return;
    }

    var shown = event;
    final encryption = client.encryption;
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
      final base = room.isDirectChat ? sender : roomName;
      title = state.signedInClients.length > 1
          ? '$base · ${client.userID?.localpart ?? ''}'
          : base;
      body = room.isDirectChat ? text : '$sender: $text';
    }

    try {
      await _plugin.show(
        id: _idFor(room.id),
        title: title,
        body: body,
        payload: '${state.nameOf(client)}|${room.id}',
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

  Future<void> showMissedCall(CallSession session) async {
    if (!_ready || !state.notificationsEnabled) return;
    final room = session.room;
    final name = room.getLocalizedDisplayname(PrismFormat.i18n);
    try {
      await _plugin.show(
        id: _idFor('call-${room.id}'),
        title: 'Missed call',
        body: name,
        payload: '${state.nameOf(room.client)}|${room.id}',
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            'calls',
            'Calls',
            channelDescription: 'Missed calls',
            importance: Importance.high,
            priority: Priority.high,
            category: AndroidNotificationCategory.missedCall,
          ),
          iOS: DarwinNotificationDetails(threadIdentifier: room.id),
          macOS: DarwinNotificationDetails(threadIdentifier: room.id),
          linux: const LinuxNotificationDetails(),
          windows: const WindowsNotificationDetails(),
        ),
      );
    } catch (_) {}
  }

  Future<void> dispose() async {
    WidgetsBinding.instance.removeObserver(this);
    for (final sub in _subs.values) {
      await sub.cancel();
    }
    _subs.clear();
  }
}
