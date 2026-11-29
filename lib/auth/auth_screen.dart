import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:matrix/matrix.dart';

import '../services/matrix_bootstrap.dart';
import '../services/oauth_sign_in.dart';
import '../state/app_state.dart';
import '../theme/palette.dart';
import '../widgets/chunky_button.dart';
import '../widgets/prism_mascot.dart';
import 'registration.dart';
import 'sign_up_flow.dart';

enum _Probe { checking, oauth, password, unreachable }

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
  bool _usePassword = false;
  String? _error;
  _Probe _probe = _Probe.checking;
  String _probed = '';
  Timer? _debounce;
  Timer? _nameDebounce;
  bool? _nameFree;
  String? _nameProblem;
  String _nameChecked = '';

  static const signUpServer = AppState.defaultServer;

  @override
  void initState() {
    super.initState();
    final state = PrismScope.read(context);
    _signUp = state.wantsSignUp;
    _server = TextEditingController(text: state.homeserver);
    _checkServer();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _nameDebounce?.cancel();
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

  bool get _oauth => _probe == _Probe.oauth;

  bool get _showPasswordForm =>
      _probe == _Probe.password || (_oauth && _usePassword && !_signUp);

  bool get _formValid {
    if (_probe == _Probe.checking || _probe == _Probe.unreachable) {
      return false;
    }
    if (_localpart.isEmpty || _password.text.isEmpty) return false;
    if (_signUp && _password.text != _confirm.text) return false;
    if (_signUp && _nameFree == false) return false;
    return true;
  }

  void _onServerChanged(String _) {
    _debounce?.cancel();
    setState(() {
      _probe = _Probe.checking;
      _error = null;
    });
    _debounce = Timer(const Duration(milliseconds: 650), _checkServer);
  }

  Future<void> _checkServer() async {
    final name = _serverName;
    _probed = name;
    if (name.isEmpty) {
      setState(() => _probe = _Probe.unreachable);
      return;
    }
    final client = PrismScope.read(context).client;
    _Probe result;
    result = await _probeHost(client, name);
    if (result == _Probe.unreachable && !name.startsWith('matrix.')) {
      result = await _probeHost(client, 'matrix.$name');
    }
    if (!mounted || _probed != name) return;
    setState(() => _probe = result);
    _scheduleNameCheck();
  }

  Future<_Probe> _probeHost(Client client, String host) async {
    try {
      final (_, _, _, metadata) = await client.checkHomeserver(
        Uri.https(host),
        fetchAuthMetadata: true,
      );
      return metadata != null ? _Probe.oauth : _Probe.password;
    } catch (e) {
      Logs().w('Homeserver check failed for $host', e);
      return _Probe.unreachable;
    }
  }

  void _onUsernameChanged(String value) {
    final raw = value.trim();
    final colon = raw.indexOf(':');
    if (raw.startsWith('@') && colon > 0 && colon < raw.length - 1) {
      final server = raw.substring(colon + 1);
      if (server != _server.text) {
        _server.text = server;
        _onServerChanged(server);
      }
    }
    _scheduleNameCheck();
    setState(() {});
  }

  void _scheduleNameCheck() {
    _nameDebounce?.cancel();
    _nameFree = null;
    _nameProblem = null;
    if (!_signUp || _probe != _Probe.password || _localpart.isEmpty) return;
    _nameDebounce = Timer(const Duration(milliseconds: 500), _checkName);
  }

  Future<void> _checkName() async {
    final name = _localpart;
    _nameChecked = name;
    final client = PrismScope.read(context).client;
    bool? free;
    String? problem;
    try {
      free = await client.checkUsernameAvailability(name) ?? true;
    } on MatrixException catch (e) {
      free = false;
      problem = switch (e.error) {
        MatrixError.M_USER_IN_USE => 'That username is taken.',
        MatrixError.M_INVALID_USERNAME => 'Use only a–z, 0–9 and . _ = - /',
        _ => null,
      };
      if (problem == null) free = null;
    } catch (_) {
      free = null;
    }
    if (!mounted || _nameChecked != name || _localpart != name) return;
    setState(() {
      _nameFree = free;
      _nameProblem = problem;
    });
  }

  void _useSignUpServer() {
    _server.text = signUpServer;
    _onServerChanged(signUpServer);
  }

  Future<void> _continueInBrowser() async {
    if (_busy || !_oauth) return;
    final state = PrismScope.read(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await state.setHomeserver(_serverName);
      await OAuthSignIn.run(state, signUp: _signUp);
    } on OAuthCancelled {
      if (mounted) setState(() => _busy = false);
    } on OidcException catch (e) {
      _fail(e.errorDescription ?? 'Sign in was not completed (${e.error}).');
    } on MatrixException catch (e) {
      _fail(_describe(e));
    } catch (e) {
      _fail('Something went wrong. $e');
    }
  }

  Future<void> _submitPassword() async {
    if (!_formValid || _busy) return;
    final state = PrismScope.read(context);
    final client = state.client;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await state.setHomeserver(_serverName);
      if (_signUp) {
        final registration = Registration(
          client: client,
          username: _localpart,
          password: _password.text,
        );
        final done = await registration.start();
        if (done || !mounted) return;
        setState(() => _busy = false);
        await SignUpFlow.open(context, registration);
        return;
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
      _fail('Something went wrong. $e');
    }
  }

  String _describe(MatrixException e) {
    if (e.errcode == 'M_WEAK_PASSWORD') return 'Pick a stronger password.';
    if (_signUp && e.error == MatrixError.M_FORBIDDEN) {
      return '$_serverName isn’t accepting new accounts. Try $signUpServer.';
    }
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
    final server = _serverName.isEmpty ? 'your server' : _serverName;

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
                    if (state.canCancelAdding)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: CupertinoButton(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          onPressed: _busy ? null : state.cancelAdding,
                          child: Text(
                            'Cancel',
                            style: TextStyle(color: secondary),
                          ),
                        ),
                      ),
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
                          onValueChanged: (v) {
                            setState(() {
                              _signUp = v ?? false;
                              _error = null;
                            });
                            _scheduleNameCheck();
                          },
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
                      footer: _footer(secondary),
                      children: [
                        CupertinoTextFormFieldRow(
                          controller: _server,
                          prefix: const _Label('Server'),
                          placeholder: AppState.defaultServer,
                          keyboardType: TextInputType.url,
                          autocorrect: false,
                          enabled: !_busy,
                          onChanged: _onServerChanged,
                        ),
                        if (_showPasswordForm) ...[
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
                            onFieldSubmitted: (_) => _submitPassword(),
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
                              onFieldSubmitted: (_) => _submitPassword(),
                            ),
                        ],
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
                      child: _actions(server),
                    ),
                    const SizedBox(height: 12),
                    CupertinoButton(
                      onPressed: _busy ? null : state.replayOnboarding,
                      child: Text(
                        'Take the tour again',
                        style: TextStyle(color: secondary, fontSize: 15),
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

  Widget _footer(Color secondary) {
    final style = TextStyle(fontSize: 13, color: secondary, height: 1.35);
    switch (_probe) {
      case _Probe.checking:
        return Row(
          children: [
            const CupertinoActivityIndicator(radius: 7),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Checking $_serverName…',
                style: style,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        );
      case _Probe.unreachable:
        return Text(
          _serverName.isEmpty
              ? 'Enter the server your account lives on.'
              : 'Couldn’t reach $_serverName. Check the address.',
          style: style.copyWith(color: CupertinoColors.systemRed),
        );
      case _Probe.oauth when !_showPasswordForm:
        return Text(
          _signUp
              ? 'You’ll pick your username and password on $_serverName’s secure page, then come right back.'
              : 'You’ll sign in on $_serverName’s secure page, then come right back.',
          style: style,
        );
      case _ when _signUp && _nameProblem != null:
        return Text(
          _nameProblem!,
          style: style.copyWith(color: CupertinoColors.systemRed),
        );
      case _ when _signUp && _nameFree == true:
        return Row(
          children: [
            const Icon(
              CupertinoIcons.checkmark_circle_fill,
              size: 15,
              color: PrismColors.success,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '@$_localpart:$_serverName is available',
                style: style,
              ),
            ),
          ],
        );
      case _:
        return Text(
          _signUp
              ? 'Your ID will be @${_localpart.isEmpty ? 'name' : _localpart}:$_serverName'
              : 'You can also type your full ID, like @alex:matrix.org',
          style: style,
        );
    }
  }

  Widget _actions(String server) {
    final ready = _probe != _Probe.checking && _probe != _Probe.unreachable;
    if (!_showPasswordForm) {
      return Column(
        children: [
          ChunkyButton(
            label: 'Continue to $server',
            icon: CupertinoIcons.lock_fill,
            loading: _busy,
            onPressed: ready ? _continueInBrowser : null,
          ),
          if (_signUp && _serverName != signUpServer) ...[
            const SizedBox(height: 12),
            ChunkyButton(
              label: 'Sign up in Prism on $signUpServer',
              style: ChunkyStyle.outline,
              onPressed: _busy ? null : _useSignUpServer,
            ),
          ],
          if (!_signUp) ...[
            const SizedBox(height: 12),
            ChunkyButton(
              label: 'Use password instead',
              style: ChunkyStyle.outline,
              onPressed: _busy
                  ? null
                  : () => setState(() {
                      _usePassword = true;
                      _error = null;
                    }),
            ),
          ],
        ],
      );
    }
    return Column(
      children: [
        ChunkyButton(
          label: _signUp ? 'Create account' : 'Sign in',
          loading: _busy,
          onPressed: _formValid ? _submitPassword : null,
        ),
        if (_oauth) ...[
          const SizedBox(height: 12),
          ChunkyButton(
            label: 'Sign in with browser',
            style: ChunkyStyle.outline,
            onPressed: _busy
                ? null
                : () => setState(() {
                    _usePassword = false;
                    _error = null;
                  }),
          ),
        ],
      ],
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
