import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:prism/app.dart';
import 'package:prism/auth/auth_screen.dart';
import 'package:prism/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Client client;

  setUpAll(() async {
    sqfliteFfiInit();
    client = Client(
      'PrismTest',
      database: await MatrixSdkDatabase.init(
        'prism_test',
        database: await databaseFactoryFfi.openDatabase(inMemoryDatabasePath),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
  });

  Future<AppState> pumpApp(WidgetTester tester, Size size) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final state = AppState(client: client, prefs: prefs);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(PrismApp(state: state));
    await tester.pump(const Duration(milliseconds: 600));
    return state;
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(find.text(label).last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
  }

  for (final size in const [Size(390, 844), Size(1280, 800)]) {
    testWidgets('walks the onboarding at ${size.width.toInt()}px', (
      tester,
    ) async {
      final state = await pumpApp(tester, size);

      expect(find.text('Prism'), findsOneWidget);
      await tap(tester, 'Get started');
      expect(find.textContaining("I'm Pip"), findsOneWidget);
      await tap(tester, 'Continue');

      expect(find.text('What brings you to Prism?'), findsOneWidget);
      await tap(tester, 'Privacy');
      await tap(tester, 'Continue');

      await tap(tester, "I'm brand new");
      await tap(tester, 'Continue');

      await tap(tester, '@alex:matrix.org');
      await tap(tester, 'Check');
      expect(find.text('Nicely done!'), findsOneWidget);
      await tap(tester, 'Continue');

      expect(find.text('Recommended'), findsOneWidget);
      await tap(tester, 'Continue');

      await tester.tap(find.bySemanticsLabel('Teal'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(state.accent.name, 'Teal');
      await tap(tester, 'Looks great');

      expect(find.text("You're all set!"), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tap(tester, 'Create my account');

      expect(state.onboarded, isTrue);
      expect(state.homeserver, 'matrix.org');
      expect(find.byType(AuthScreen), findsOneWidget);
      expect(find.text('Create your account'), findsWidgets);
    });
  }

  testWidgets('wrong quiz answer shows the correction', (tester) async {
    await pumpApp(tester, const Size(390, 844));
    await tap(tester, 'Get started');
    await tap(tester, 'Continue');
    await tap(tester, 'Work and teams');
    await tap(tester, 'Continue');
    await tap(tester, 'I run my own server');
    await tap(tester, 'Continue');
    await tap(tester, 'alex@matrix.org');
    await tap(tester, 'Check');
    expect(find.text('Not quite'), findsOneWidget);
    expect(find.textContaining('The answer is'), findsOneWidget);
    expect(find.text('SERVER'), findsOneWidget);
    await tap(tester, 'Got it');
    expect(find.text('Another server'), findsOneWidget);
    await tester.enterText(find.byType(CupertinoTextField), 'chat.example.org');
    await tester.pump();
    await tap(tester, 'Continue');
    await tap(tester, 'Looks great');
    expect(find.text('chat.example.org'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('existing account skips straight to sign in', (tester) async {
    final state = await pumpApp(tester, const Size(390, 844));
    await tap(tester, 'I already have an account');
    expect(state.onboarded, isTrue);
    expect(state.wantsSignUp, isFalse);
    expect(find.text('Welcome back'), findsOneWidget);
  });
}
