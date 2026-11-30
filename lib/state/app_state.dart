import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/app_icon.dart';
import '../services/call_service.dart';
import '../services/notification_service.dart';
import '../services/update_service.dart';
import '../theme/palette.dart';
import '../widgets/prism_mascot.dart';

enum ThemeChoice { system, light, dark }

enum BubbleStyle { solid, gradient, prism }

class AppState extends ChangeNotifier with WidgetsBindingObserver {
  AppState({
    required Client client,
    required this.prefs,
    String name = 'prism',
    this.createClient,
  }) {
    _add(client, name);
    WidgetsBinding.instance.addObserver(this);
  }

  final SharedPreferences prefs;
  final Future<Client> Function(String name)? createClient;

  final navigatorKey = GlobalKey<NavigatorState>();
  CallService? _calls;

  CallService? get calls => _calls;

  set calls(CallService? service) {
    _calls = service;
    if (service == null) return;
    for (final c in clients) {
      service.attach(c);
    }
  }

  final List<Client> clients = [];
  final Map<Client, String> _names = {};
  final Set<Client> _signedIn = {};
  int _active = 0;

  static const _accountsKey = 'accounts';
  static const _activeKey = 'active_account';

  Client get client => clients[_active];

  String nameOf(Client c) => _names[c] ?? 'prism';

  List<Client> get signedInClients =>
      clients.where((c) => c.isLogged()).toList(growable: false);

  static List<String> savedAccounts(SharedPreferences prefs) =>
      prefs.getStringList(_accountsKey) ?? const ['prism'];

  static String savedActive(SharedPreferences prefs) =>
      prefs.getString(_activeKey) ?? 'prism';

  void _add(Client c, String name) {
    clients.add(c);
    _names[c] = name;
    if (c.isLogged()) _signedIn.add(c);
    c.onLoginStateChanged.stream.listen((login) {
      if (login == LoginState.loggedIn) {
        _signedIn.add(c);
      } else if (_signedIn.remove(c) && clients.length > 1) {
        _remove(c);
        return;
      }
      notifyListeners();
    });
    notifications?.attach(c);
    _calls?.attach(c);
  }

  void addRestored(Client c, String name) => _add(c, name);

  void restoreActive() {
    final name = savedActive(prefs);
    final index = clients.indexWhere((c) => _names[c] == name);
    if (index >= 0) _active = index;
  }

  Future<void> _saveAccounts() async {
    await prefs.setStringList(_accountsKey, [
      for (final c in clients) _names[c]!,
    ]);
    await prefs.setString(_activeKey, _names[client]!);
  }

  Future<void> switchTo(Client c) async {
    final index = clients.indexOf(c);
    if (index < 0 || index == _active) return;
    _active = index;
    await _saveAccounts();
    notifyListeners();
  }

  Future<void> addAccount() async {
    final create = createClient;
    if (create == null) return;
    final name = 'prism-${DateTime.now().millisecondsSinceEpoch}';
    final c = await create(name);
    _add(c, name);
    _active = clients.length - 1;
    await _saveAccounts();
    notifyListeners();
  }

  bool get canCancelAdding =>
      !client.isLogged() && clients.any((c) => c.isLogged());

  Future<void> cancelAdding() async {
    if (!canCancelAdding) return;
    _remove(client);
  }

  void _remove(Client c) {
    final index = clients.indexOf(c);
    if (index < 0) return;
    clients.removeAt(index);
    _names.remove(c);
    notifications?.detach(c);
    _calls?.detach(c);
    if (_active >= clients.length || _active == index) {
      final next = clients.indexWhere((x) => x.isLogged());
      _active = next < 0 ? 0 : next;
    } else if (index < _active) {
      _active--;
    }
    _saveAccounts();
    c.dispose().catchError((_) {});
    notifyListeners();
  }

  static const _lockKey = 'app_lock';
  static const _relockAfter = Duration(seconds: 60);
  late bool locked = appLockEnabled;
  DateTime? _backgroundSince;

  bool get appLockEnabled => prefs.getBool(_lockKey) ?? false;

  Future<void> setAppLockEnabled(bool value) async {
    await prefs.setBool(_lockKey, value);
    if (!value) locked = false;
    notifyListeners();
  }

  void unlock() {
    locked = false;
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _backgroundSince ??= DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final since = _backgroundSince;
      _backgroundSince = null;
      if (appLockEnabled &&
          !locked &&
          since != null &&
          DateTime.now().difference(since) >= _relockAfter) {
        locked = true;
        notifyListeners();
      }
    }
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

  final ValueNotifier<String?> roomRequest = ValueNotifier(null);
  NotificationService? notifications;

  static const _notificationsKey = 'notifications';
  static const _bubbleKey = 'bubble_style';
  static const _firstMessageKey = 'first_message_sent';

  BubbleStyle get bubbleStyle =>
      BubbleStyle.values[(prefs.getInt(_bubbleKey) ?? 0).clamp(0, 2)];

  Future<void> setBubbleStyle(BubbleStyle value) async {
    await prefs.setInt(_bubbleKey, value.index);
    notifyListeners();
  }

  bool takeFirstMessage() {
    if (prefs.getBool(_firstMessageKey) ?? false) return false;
    prefs.setBool(_firstMessageKey, true);
    return true;
  }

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

  Future<void> openRoomFor(String account, String roomId) async {
    final target = clients.where((c) => _names[c] == account).firstOrNull;
    if (target != null && target != client) {
      await switchTo(target);
      WidgetsBinding.instance.addPostFrameCallback((_) => openRoom(roomId));
      return;
    }
    openRoom(roomId);
  }

  static const _onboardedKey = 'onboarded';
  static const _accentKey = 'accent_name';
  static const _themeKey = 'theme';
  static const _homeserverKey = 'homeserver';
  static const _intentsKey = 'intents';
  static const _experienceKey = 'experience';
  static const _wantsSignUpKey = 'wants_sign_up';
  static const _iconMoodKey = 'icon_mood';
  static const _autoUpdateKey = 'auto_update';

  late final UpdateService updates = UpdateService(prefs)
    ..autoUpdate = () => autoUpdate;

  bool get autoUpdate => prefs.getBool(_autoUpdateKey) ?? true;

  Future<void> setAutoUpdate(bool value) async {
    await prefs.setBool(_autoUpdateKey, value);
    notifyListeners();
  }

  MascotMood get iconMood {
    final name = prefs.getString(_iconMoodKey);
    return AppIcon.moods.firstWhere(
      (m) => m.name == name,
      orElse: () => MascotMood.happy,
    );
  }

  Future<void> setIconMood(MascotMood mood) async {
    await prefs.setString(_iconMoodKey, mood.name);
    notifyListeners();
    await syncAppIcon();
  }

  Future<void> syncAppIcon() =>
      AppIcon.apply(prefs.getString(_accentKey) ?? 'Mono', iconMood);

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
    await syncAppIcon();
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
    await syncAppIcon();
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
