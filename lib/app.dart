import 'package:cupertino_ui/cupertino_ui.dart';

import 'auth/auth_screen.dart';
import 'auth/lock_screen.dart';
import 'home/home_shell.dart';
import 'onboarding/onboarding_flow.dart';
import 'state/app_state.dart';

class PrismApp extends StatelessWidget {
  const PrismApp({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return PrismScope(
      state: state,
      child: ListenableBuilder(
        listenable: state,
        builder: (context, _) => CupertinoApp(
          title: 'Prism',
          debugShowCheckedModeBanner: false,
          navigatorKey: state.navigatorKey,
          theme: CupertinoThemeData(
            primaryColor: state.accent.color,
            primaryContrastingColor: state.accent.on,
            brightness: state.brightness,
          ),
          home: const _Root(),
        ),
      ),
    );
  }
}

class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final state = PrismScope.of(context);
    final Widget page;
    final String key;
    if (state.onboarded && state.locked) {
      page = const LockScreen();
      key = 'lock';
    } else if (!state.onboarded) {
      page = const OnboardingFlow();
      key = 'onboarding';
    } else if (!state.loggedIn) {
      page = const AuthScreen();
      key = 'auth';
    } else {
      page = const HomeShell();
      key = 'home:${state.client.userID}';
    }
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 420),
      switchInCurve: Curves.easeOutCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween(begin: 0.98, end: 1.0).animate(animation),
          child: child,
        ),
      ),
      child: KeyedSubtree(key: ValueKey(key), child: page),
    );
  }
}
