import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'services/matrix_bootstrap.dart';
import 'state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final client = await MatrixBootstrap.createClient();
  runApp(
    PrismApp(
      state: AppState(client: client, prefs: prefs),
    ),
  );
}
