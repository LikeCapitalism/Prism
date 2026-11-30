import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'services/call_service.dart';
import 'services/matrix_bootstrap.dart';
import 'services/notification_service.dart';
import 'services/push_service.dart';
import 'settings/update_ui.dart';
import 'state/app_state.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isAndroid && args.contains('--unifiedpush-bg')) {
    await PushService.init();
    return;
  }
  final prefs = await SharedPreferences.getInstance();
  final names = AppState.savedAccounts(prefs);
  final first = await MatrixBootstrap.createClient(names.first);
  final state = AppState(
    client: first,
    prefs: prefs,
    name: names.first,
    createClient: MatrixBootstrap.createClient,
  );
  for (final name in names.skip(1)) {
    final c = await MatrixBootstrap.createClient(name);
    if (c.isLogged()) {
      state.addRestored(c, name);
    } else {
      await c.dispose();
    }
  }
  if (await state.updates.applyPendingOnLaunch()) return;
  await state.updates.cleanUp();
  state.restoreActive();
  final notifications = NotificationService(state);
  state.notifications = notifications;
  await notifications.start();
  state.calls = CallService(state);
  await PushService.init(state: state);
  state.updates.onPrompt = (_) => showUpdatePrompt(state);
  runApp(PrismApp(state: state));
  state.updates.start();
  state.syncAppIcon();
}
