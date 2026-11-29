import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/notification_service.dart';
import '../theme/palette.dart';

enum ThemeChoice { system, light, dark }

class AppState extends ChangeNotifier with WidgetsBindingObserver {
  AppState({required this.client, required this.prefs}) {
    client.onLoginStateChanged.stream.listen((_) => notifyListeners());
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangePlatformBrightness() {
    if (theme == ThemeChoice.system) notifyListeners();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  final Client client;
  final SharedPreferences prefs;

  final ValueNotifier<String?> roomRequest = ValueNotifier(null);
  NotificationService? notifications;

  static const _notificationsKey = 'notifications';

  bool get notificationsEnabled => prefs.getBool(_notificationsKey) ?? true;

  Future<void> setNotificationsEnabled(bool value) async {
    await prefs.setBool(_notificationsKey, value);
    notifyListeners();
    if (value) await notifications?.requestPermission();
  }

  String? activeRoomId;

  void openRoom(String roomId) {
    roomRequest.value = null;
    roomRequest.value = roomId;
  }

  static const _onboardedKey = 'onboarded';
  static const _accentKey = 'accent_name';
  static const _themeKey = 'theme';
  static const _homeserverKey = 'homeserver';
  static const _intentsKey = 'intents';
  static const _experienceKey = 'experience';
  static const _wantsSignUpKey = 'wants_sign_up';

  bool get onboarded => prefs.getBool(_onboardedKey) ?? false;

  bool get loggedIn => client.isLogged();

  Brightness get effectiveBrightness =>
      brightness ??
      WidgetsBinding.instance.platformDispatcher.platformBrightness;

  List<PrismAccent> get accents => PrismAccent.palette(effectiveBrightness);

  PrismAccent get accent {
    final name = prefs.getString(_accentKey) ?? 'Mono';
    return accents.firstWhere(
      (a) => a.name == name,
      orElse: () => accents.first,
    );
  }

  ThemeChoice get theme =>
      ThemeChoice.values[(prefs.getInt(_themeKey) ?? ThemeChoice.dark.index)
          .clamp(0, 2)];

  Brightness? get brightness => switch (theme) {
    ThemeChoice.system => null,
    ThemeChoice.light => Brightness.light,
    ThemeChoice.dark => Brightness.dark,
  };

  static const defaultServer = 'likecapitalism.de';

  String get homeserver => prefs.getString(_homeserverKey) ?? defaultServer;

  bool get wantsSignUp => prefs.getBool(_wantsSignUpKey) ?? true;

  List<String> get intents => prefs.getStringList(_intentsKey) ?? const [];

  String? get experience => prefs.getString(_experienceKey);

  Future<void> setAccent(PrismAccent value) async {
    await prefs.setString(_accentKey, value.name);
    notifyListeners();
  }

  Future<void> setTheme(ThemeChoice value) async {
    await prefs.setInt(_themeKey, value.index);
    notifyListeners();
  }

  Future<void> setHomeserver(String value) async {
    await prefs.setString(_homeserverKey, value);
    notifyListeners();
  }

  Future<void> completeOnboarding({
    required String homeserver,
    required PrismAccent accent,
    required bool wantsSignUp,
    List<String> intents = const [],
    String? experience,
  }) async {
    await prefs.setString(_homeserverKey, homeserver);
    await prefs.setString(_accentKey, accent.name);
    await prefs.setBool(_wantsSignUpKey, wantsSignUp);
    await prefs.setStringList(_intentsKey, intents);
    if (experience != null) await prefs.setString(_experienceKey, experience);
    await prefs.setBool(_onboardedKey, true);
    notifyListeners();
  }

  String? oauthClientId(String key) => prefs.getString('oauth_client:$key');

  Future<void> saveOauthClientId(String key, String id) =>
      prefs.setString('oauth_client:$key', id);

  Future<void> replayOnboarding() async {
    await prefs.setBool(_onboardedKey, false);
    notifyListeners();
  }
}

class PrismScope extends InheritedNotifier<AppState> {
  const PrismScope({super.key, required AppState state, required super.child})
    : super(notifier: state);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PrismScope>()!.notifier!;

  static AppState read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<PrismScope>()!.notifier!;
}
