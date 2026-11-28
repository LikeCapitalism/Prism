import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/palette.dart';

enum ThemeChoice { system, light, dark }

class AppState extends ChangeNotifier {
  AppState({required this.client, required this.prefs}) {
    client.onLoginStateChanged.stream.listen((_) => notifyListeners());
  }

  final Client client;
  final SharedPreferences prefs;

  static const _onboardedKey = 'onboarded';
  static const _accentKey = 'accent';
  static const _themeKey = 'theme';
  static const _homeserverKey = 'homeserver';
  static const _intentsKey = 'intents';
  static const _experienceKey = 'experience';
  static const _wantsSignUpKey = 'wants_sign_up';

  bool get onboarded => prefs.getBool(_onboardedKey) ?? false;

  bool get loggedIn => client.isLogged();

  PrismAccent get accent {
    final index = prefs.getInt(_accentKey) ?? 0;
    return PrismAccent.all[index.clamp(0, PrismAccent.all.length - 1)];
  }

  ThemeChoice get theme =>
      ThemeChoice.values[(prefs.getInt(_themeKey) ?? 0).clamp(0, 2)];

  Brightness? get brightness => switch (theme) {
    ThemeChoice.system => null,
    ThemeChoice.light => Brightness.light,
    ThemeChoice.dark => Brightness.dark,
  };

  String get homeserver => prefs.getString(_homeserverKey) ?? 'matrix.org';

  bool get wantsSignUp => prefs.getBool(_wantsSignUpKey) ?? true;

  List<String> get intents => prefs.getStringList(_intentsKey) ?? const [];

  String? get experience => prefs.getString(_experienceKey);

  Future<void> setAccent(PrismAccent value) async {
    await prefs.setInt(_accentKey, PrismAccent.all.indexOf(value));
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
    await prefs.setInt(_accentKey, PrismAccent.all.indexOf(accent));
    await prefs.setBool(_wantsSignUpKey, wantsSignUp);
    await prefs.setStringList(_intentsKey, intents);
    if (experience != null) await prefs.setString(_experienceKey, experience);
    await prefs.setBool(_onboardedKey, true);
    notifyListeners();
  }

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
