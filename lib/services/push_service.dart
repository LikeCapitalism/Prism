import 'dart:convert';
import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:matrix/matrix.dart';
import 'package:unifiedpush_platform_interface/data/push_endpoint.dart';
import 'package:unifiedpush_platform_interface/data/push_message.dart';
import 'package:unifiedpush_platform_interface/unifiedpush_platform_interface.dart';

import '../state/app_state.dart';
import 'matrix_bootstrap.dart';

abstract final class PushService {
  static const appId = 'de.likecapitalism.prism.android';
  static AppState? _state;
  static String? distributor;

  static bool get supported => Platform.isAndroid;

  static UnifiedPushPlatform get _push => UnifiedPushPlatform.instance;

  static Future<void> init({AppState? state}) async {
    if (!supported) return;
    _state = state;
    await _push.initializeCallback(
      onNewEndpoint: _onNewEndpoint,
      onMessage: _onMessage,
      onRegistrationFailed: (_, _) {},
      onUnregistered: (_) {},
    );
    distributor = await _push.getDistributor();
  }

  static Future<bool> registerAll() async {
    final state = _state;
    if (!supported || state == null || !state.notificationsEnabled) {
      return false;
    }
    final found = await _push.tryUseCurrentOrDefaultDistributor();
    if (!found) return false;
    distributor = await _push.getDistributor();
    for (final client in state.signedInClients) {
      await _push.register(state.nameOf(client), const [], null, null);
    }
    return true;
  }

  static Future<List<String>> distributors() async =>
      supported ? await _push.getDistributors(const []) : const [];

  static Future<void> useDistributor(String name) async {
    await _push.saveDistributor(name);
    distributor = name;
    await registerAll();
  }

  static Future<void> _onNewEndpoint(
    PushEndpoint endpoint,
    String instance,
  ) async {
    final state = _state;
    if (state == null) return;
    final client = state.signedInClients
        .where((c) => state.nameOf(c) == instance)
        .firstOrNull;
    if (client == null) return;
    final pushUri = Uri.parse(endpoint.url);
    final gateway = pushUri.replace(
      path: '/_matrix/push/v1/notify',
      query: null,
    );
    try {
      await client.postPusher(
        Pusher(
          appId: appId,
          pushkey: endpoint.url,
          appDisplayName: 'Prism',
          deviceDisplayName: MatrixBootstrap.deviceName(),
          kind: 'http',
          lang: 'en',
          data: PusherData(url: gateway),
        ),
        append: false,
      );
    } catch (e) {
      Logs().w('Could not register pusher', e);
    }
  }

  static Future<void> _onMessage(PushMessage message, String instance) async {
    Map<String, Object?> notification;
    try {
      final json = jsonDecode(utf8.decode(message.content));
      notification = Map<String, Object?>.from(
        (json is Map && json['notification'] is Map)
            ? json['notification'] as Map
            : json as Map,
      );
    } catch (_) {
      return;
    }
    final roomId = notification['room_id'] as String?;
    if (roomId == null) return;
    final state = _state;
    if (state != null && state.activeRoomId == roomId) return;

    final roomName = notification['room_name'] as String?;
    final sender =
        (notification['sender_display_name'] as String?) ??
        (notification['sender'] as String?);
    final content = notification['content'];
    final body = content is Map && content['body'] is String
        ? content['body'] as String
        : 'New encrypted message';
    final title = roomName ?? sender ?? 'Prism';
    final text = roomName != null && sender != null ? '$sender: $body' : body;

    final plugin = FlutterLocalNotificationsPlugin();
    await plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
    await plugin.show(
      id: roomId.hashCode & 0x7fffffff,
      title: title,
      body: text,
      payload: '$instance|$roomId',
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'messages',
          'Messages',
          channelDescription: 'New messages and invites',
          importance: Importance.high,
          priority: Priority.high,
          groupKey: roomId,
          category: AndroidNotificationCategory.message,
        ),
      ),
    );
  }
}
