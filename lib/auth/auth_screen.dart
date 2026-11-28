import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:matrix/matrix.dart';

import '../services/matrix_bootstrap.dart';
import '../state/app_state.dart';
import '../widgets/chunky_button.dart';
import '../widgets/prism_mascot.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  late bool _signUp;
  late final TextEditingController _server;
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final state = PrismScope.read(context);
    _signUp = state.wantsSignUp;
    _server = TextEditingController(text: state.homeserver);
  }

  @override
  void dispose() {
    _server.dispose();
    _username.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  String get _serverName => _server.text
      .trim()
      .replaceFirst(RegExp(r'^https?://'), '')
      .replaceAll(RegExp(r'/+$'), '');

  String get _localpart {
    final raw = _username.text.trim();
    if (raw.startsWith('@') && raw.contains(':')) {
      return raw.substring(1, raw.indexOf(':'));
    }
    return raw.replaceFirst('@', '');
  }

  bool get _valid {
    if (_serverName.isEmpty || _localpart.isEmpty || _password.text.isEmpty) {
      return false;
    }
    if (_signUp && _password.text != _confirm.text) return false;
    return true;
  }

  void _onUsernameChanged(String value) {
    final raw = value.trim();
    final colon = raw.indexOf(':');
    if (raw.startsWith('@') && colon > 0 && colon < raw.length - 1) {
      _server.text = raw.substring(colon + 1);
    }
    setState(() {});
  }

  Future<void> _submit() async {
    if (!_valid || _busy) return;
    final state = PrismScope.read(context);
    final client = state.client;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      try {
        await client.checkHomeserver(Uri.https(_serverName));
      } catch (_) {
        throw _AuthProblem(
          "Couldn't reach $_serverName. Check the address and your connection.",
        );
      }
      await state.setHomeserver(_serverName);
      if (_signUp) {
        await _register(client);
      } else {
        await client.login(
          LoginType.mLoginPassword,
          identifier: AuthenticationUserIdentifier(user: _localpart),
          password: _password.text,
          initialDeviceDisplayName: MatrixBootstrap.deviceName(),
        );
      }
    } on _AuthProblem catch (e) {
      _fail(e.message);
    } on MatrixException catch (e) {
      _fail(_describe(e));
    } catch (e) {
      _fail('Something went wrong. ${e.toString()}');
    }
  }

  Future<void> _register(Client client) async {
    AuthenticationData? auth;
    for (var attempt = 0; attempt < 4; attempt++) {
      try {
        await client.register(
          username: _localpart,
          password: _password.text,
          initialDeviceDisplayName: MatrixBootstrap.deviceName(),
          auth: auth,
        );
        return;
      } on MatrixException catch (e) {
        final flows = e.authenticationFlows;
        if (flows == null || e.session == null) rethrow;
        final completed = (e.raw['completed'] as List?)?.cast<String>() ?? [];
        const supported = {
          AuthenticationTypes.dummy,
          AuthenticationTypes.token,
          'm.login.terms',
        };
        final flow = flows.firstWhere(
          (f) => f.stages.every(
            (s) => s == AuthenticationTypes.dummy || s == 'm.login.terms',
          ),
          orElse: () => const AuthenticationFlow([]),
        );
        final next = flow.stages.where((s) => !completed.contains(s));
        if (flow.stages.isEmpty ||
            next.isEmpty ||
            !supported.contains(next.first)) {
          throw _AuthProblem(
            '$_serverName needs extra checks to sign up, like a captcha or email. '
            'Create your account on its website, then sign in here.',
          );
        }
        auth = AuthenticationData(type: next.first, session: e.session);
      }
    }
    throw _AuthProblem('Sign up did not finish. Please try again.');
  }

  String _describe(MatrixException e) {
    if (e.errcode == 'M_WEAK_PASSWORD') return 'Pick a stronger password.';
    switch (e.error) {
      case MatrixError.M_FORBIDDEN:
        return 'That username and password don’t match.';
      case MatrixError.M_USER_IN_USE:
        return 'That username is taken. Try another one.';
      case MatrixError.M_INVALID_USERNAME:
        return 'Usernames can only use a–z, 0–9 and . _ = - /';
      case MatrixError.M_LIMIT_EXCEEDED:
        return 'Too many attempts. Wait a moment and try again.';
      default:
        return e.errorMessage;
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = PrismScope.of(context);
    final accent = state.accent;
    final secondary = CupertinoColors.secondaryLabel.resolveFrom(context);

    return CupertinoPageScaffold(
      backgroundColor: CupertinoColors.systemGroupedBackground,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: AutofillGroup(
                child: Column(
                  children: [
                    PrismMascot(
                      color: accent.color,
                      size: 92,
                      mood: _error != null
                          ? MascotMood.sad
                          : _busy
                          ? MascotMood.curious
                          : MascotMood.happy,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _signUp ? 'Create your account' : 'Welcome back',
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                        color: CupertinoColors.label.resolveFrom(context),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _signUp
                          ? 'Pick a username people can find you by.'
                          : 'Sign in with your Matrix account.',
                      style: TextStyle(fontSize: 16, color: secondary),
                    ),
                    const SizedBox(height: 24),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: SizedBox(
                        width: double.infinity,
                        child: CupertinoSlidingSegmentedControl<bool>(
                          groupValue: _signUp,
                          onValueChanged: (v) => setState(() {
                            _signUp = v ?? false;
                            _error = null;
                          }),
                          children: const {
                            false: Padding(
                              padding: EdgeInsets.symmetric(vertical: 6),
                              child: Text('Sign in'),
                            ),
                            true: Padding(
                              padding: EdgeInsets.symmetric(vertical: 6),
                              child: Text('Create account'),
                            ),
                          },
                        ),
                      ),
                    ),
                    CupertinoListSection.insetGrouped(
                      footer: Text(
                        _signUp
                            ? 'Your ID will be @${_localpart.isEmpty ? 'name' : _localpart}:${_serverName.isEmpty ? 'server' : _serverName}'
                            : 'You can also type your full ID, like @alex:matrix.org',
                        style: TextStyle(fontSize: 13, color: secondary),
                      ),
                      children: [
                        CupertinoTextFormFieldRow(
                          controller: _server,
                          prefix: const _Label('Server'),
                          placeholder: 'matrix.org',
                          keyboardType: TextInputType.url,
                          autocorrect: false,
                          enabled: !_busy,
                          onChanged: (_) => setState(() {}),
                        ),
                        CupertinoTextFormFieldRow(
                          controller: _username,
                          prefix: const _Label('Username'),
                          placeholder: 'alex',
                          autocorrect: false,
                          enabled: !_busy,
                          autofillHints: [
                            _signUp
                                ? AutofillHints.newUsername
                                : AutofillHints.username,
                          ],
                          onChanged: _onUsernameChanged,
                        ),
                        CupertinoTextFormFieldRow(
                          controller: _password,
                          prefix: const _Label('Password'),
                          placeholder: 'Required',
                          obscureText: true,
                          enabled: !_busy,
                          autofillHints: [
                            _signUp
                                ? AutofillHints.newPassword
                                : AutofillHints.password,
                          ],
                          textInputAction: _signUp
                              ? TextInputAction.next
                              : TextInputAction.go,
                          onChanged: (_) => setState(() {}),
                          onFieldSubmitted: (_) => _submit(),
                        ),
                        if (_signUp)
                          CupertinoTextFormFieldRow(
                            controller: _confirm,
                            prefix: const _Label('Confirm'),
                            placeholder: 'Repeat password',
                            obscureText: true,
                            enabled: !_busy,
                            textInputAction: TextInputAction.go,
                            onChanged: (_) => setState(() {}),
                            onFieldSubmitted: (_) => _submit(),
                          ),
                      ],
                    ),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 200),
                      child: _error == null
                          ? const SizedBox(width: double.infinity)
                          : Padding(
                              padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Icon(
                                    CupertinoIcons.exclamationmark_circle_fill,
                                    color: CupertinoColors.systemRed,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _error!,
                                      style: const TextStyle(
                                        color: CupertinoColors.systemRed,
                                        fontSize: 15,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: ChunkyButton(
                        label: _signUp ? 'Create account' : 'Sign in',
                        loading: _busy,
                        onPressed: _valid ? _submit : null,
                      ),
                    ),
                    const SizedBox(height: 12),
                    CupertinoButton(
                      onPressed: _busy ? null : state.replayOnboarding,
                      child: Text(
                        'Take the tour again',
                        style: TextStyle(color: accent.color, fontSize: 15),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 92,
      child: Text(
        text,
        style: TextStyle(
          fontSize: 17,
          color: CupertinoColors.label.resolveFrom(context),
        ),
      ),
    );
  }
}

class _AuthProblem implements Exception {
  _AuthProblem(this.message);

  final String message;
}
