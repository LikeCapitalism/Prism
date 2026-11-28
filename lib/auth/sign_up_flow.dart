import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:matrix/matrix.dart';
import 'package:url_launcher/url_launcher.dart';

import '../state/app_state.dart';
import '../theme/palette.dart';
import '../widgets/chunky_button.dart';
import '../widgets/option_card.dart';
import '../widgets/prism_mascot.dart';
import '../widgets/progress_track.dart';
import '../widgets/speech_bubble.dart';
import 'registration.dart';

class SignUpFlow extends StatefulWidget {
  const SignUpFlow({super.key, required this.registration});

  final Registration registration;

  static Future<void> open(BuildContext context, Registration registration) {
    return Navigator.of(context).push(
      CupertinoPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => SignUpFlow(registration: registration),
      ),
    );
  }

  @override
  State<SignUpFlow> createState() => _SignUpFlowState();
}

class _SignUpFlowState extends State<SignUpFlow> {
  final _email = TextEditingController();
  final _token = TextEditingController();
  bool _busy = false;
  bool _opened = false;
  String? _error;

  Registration get _reg => widget.registration;

  @override
  void dispose() {
    _email.dispose();
    _token.dispose();
    super.dispose();
  }

  String get _server => PrismScope.read(context).homeserver;

  Future<void> _run(Future<bool> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final done = await action();
      if (!mounted) return;
      if (done) {
        HapticFeedback.mediumImpact();
        Navigator.of(context).popUntil((route) => route.isFirst);
        return;
      }
      setState(() {
        _busy = false;
        _opened = false;
      });
    } on StageFailure catch (e) {
      _fail(e.message);
    } on MatrixException catch (e) {
      _fail(_describe(e));
    } catch (e) {
      _fail('Something went wrong. $e');
    }
  }

  String _describe(MatrixException e) {
    switch (e.errcode) {
      case 'M_THREEPID_IN_USE':
        return 'That email already belongs to an account.';
      case 'M_THREEPID_DENIED':
        return 'This server doesn’t accept that email address.';
      case 'M_USER_IN_USE':
        return 'That username was just taken. Go back and pick another.';
      case 'M_LIMIT_EXCEEDED':
        return 'Too many attempts. Wait a moment and try again.';
    }
    return e.errorMessage;
  }

  void _fail(String message) {
    if (!mounted) return;
    HapticFeedback.heavyImpact();
    setState(() {
      _busy = false;
      _error = message;
    });
  }

  Future<void> _sendEmail() async {
    final address = _email.text.trim();
    if (!address.contains('@') || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _reg.sendEmail(address);
      if (mounted) setState(() => _busy = false);
    } on MatrixException catch (e) {
      _fail(_describe(e));
    } catch (e) {
      _fail('Couldn’t send the email. $e');
    }
  }

  Future<void> _openLink(Uri uri) async {
    final inApp = Platform.isIOS || Platform.isAndroid;
    final launched = await launchUrl(
      uri,
      mode: inApp
          ? LaunchMode.inAppBrowserView
          : LaunchMode.externalApplication,
    );
    if (!launched) _fail('Couldn’t open $uri');
  }

  Future<void> _openFallback(String stage) async {
    await _openLink(_reg.fallbackUri(stage));
    if (mounted) setState(() => _opened = true);
  }

  @override
  Widget build(BuildContext context) {
    final accent = PrismScope.of(context).accent;
    final stage = _reg.nextStage;
    final (line, mood) = _coachLine(stage);

    return CupertinoPageScaffold(
      child: Column(
        children: [
          SafeArea(
            bottom: false,
            child: _centered(
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 20, 4),
                child: Row(
                  children: [
                    CupertinoButton(
                      padding: const EdgeInsets.all(8),
                      onPressed: _busy ? null : () => Navigator.pop(context),
                      child: Icon(
                        CupertinoIcons.xmark,
                        color: CupertinoColors.systemGrey.resolveFrom(context),
                        size: 24,
                        semanticLabel: 'Cancel sign up',
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(child: ProgressTrack(value: _reg.progress)),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              child: _centered(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        PrismMascot(
                          color: accent.color,
                          size: 84,
                          mood: _error != null ? MascotMood.sad : mood,
                        ),
                        const SizedBox(width: 8),
                        Expanded(child: SpeechBubble(text: _error ?? line)),
                      ],
                    ),
                    const SizedBox(height: 28),
                    ..._body(stage, accent),
                  ],
                ),
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: PrismColors.cardBorder.resolveFrom(context),
                  width: 2,
                ),
              ),
            ),
            padding: EdgeInsets.fromLTRB(
              20,
              16,
              20,
              16 +
                  (MediaQuery.viewInsetsOf(context).bottom > 0
                      ? 0
                      : MediaQuery.paddingOf(context).bottom),
            ),
            child: _centered(_actions(stage)),
          ),
        ],
      ),
    );
  }

  Widget _centered(Widget child) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: child,
    ),
  );

  (String, MascotMood) _coachLine(String? stage) => switch (stage) {
    Stages.terms => (
      'Quick read first. $_server has a few rules.',
      MascotMood.curious,
    ),
    Stages.token => (
      '$_server is invite-only. Got a code?',
      MascotMood.curious,
    ),
    Stages.email when _reg.emailSent => (
      'Check your inbox! Tap the link, then come back.',
      MascotMood.excited,
    ),
    Stages.email => (
      'What’s your email? It helps you get back in if you forget your password.',
      MascotMood.happy,
    ),
    Stages.captcha => (
      'One quick check that you’re a human.',
      MascotMood.curious,
    ),
    null => ('Almost there…', MascotMood.excited),
    _ => ('$_server needs one more step.', MascotMood.curious),
  };

  List<Widget> _body(String? stage, PrismAccent accent) {
    final secondary = CupertinoColors.secondaryLabel.resolveFrom(context);
    switch (stage) {
      case Stages.terms:
        final policies = _reg.policies;
        return [
          for (final policy in policies)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: OptionCard(
                title: policy.name,
                leading: OptionGlyph(
                  icon: CupertinoIcons.doc_text_fill,
                  color: accent.color,
                ),
                trailing: Icon(
                  CupertinoIcons.arrow_up_right,
                  size: 18,
                  color: secondary,
                ),
                onTap: () => _openLink(policy.url),
              ),
            ),
          if (policies.isEmpty)
            Text(
              'Agree to $_server’s terms to continue.',
              style: TextStyle(color: secondary, fontSize: 16),
            ),
        ];
      case Stages.token:
        return [
          _field(
            controller: _token,
            placeholder: 'Invite code',
            icon: CupertinoIcons.ticket_fill,
            onSubmitted: (_) =>
                _run(() => _reg.submitToken(_token.text.trim())),
          ),
        ];
      case Stages.email:
        if (_reg.emailSent) {
          return [
            OptionCard(
              title: _reg.email ?? '',
              subtitle: 'Link sent. It can take a minute to arrive.',
              leading: const OptionGlyph(
                icon: CupertinoIcons.envelope_open_fill,
                color: PrismColors.success,
              ),
            ),
            const SizedBox(height: 12),
            CupertinoButton(
              onPressed: _busy ? null : _sendEmail,
              child: Text(
                'Send it again',
                style: TextStyle(color: secondary, fontSize: 15),
              ),
            ),
          ];
        }
        return [
          _field(
            controller: _email,
            placeholder: 'you@example.com',
            icon: CupertinoIcons.envelope_fill,
            keyboardType: TextInputType.emailAddress,
            autofill: AutofillHints.email,
            onSubmitted: (_) => _sendEmail(),
          ),
        ];
      case null:
        return [const Center(child: CupertinoActivityIndicator(radius: 14))];
      default:
        return [
          OptionCard(
            title: stage == Stages.captcha ? 'Captcha' : 'Extra check',
            subtitle: 'Opens a short page from $_server.',
            leading: OptionGlyph(
              icon: stage == Stages.captcha
                  ? CupertinoIcons.checkmark_shield_fill
                  : CupertinoIcons.globe,
              color: accent.color,
            ),
            trailing: _opened
                ? const Icon(
                    CupertinoIcons.checkmark_circle_fill,
                    color: PrismColors.success,
                  )
                : null,
            onTap: _busy ? null : () => _openFallback(stage),
          ),
          if (_opened) ...[
            const SizedBox(height: 12),
            Text(
              'Finished the check? Tap Continue below.',
              style: TextStyle(color: secondary, fontSize: 15),
            ),
          ],
        ];
    }
  }

  Widget _actions(String? stage) {
    switch (stage) {
      case Stages.terms:
        return ChunkyButton(
          label: 'I agree',
          loading: _busy,
          onPressed: () => _run(_reg.acceptTerms),
        );
      case Stages.token:
        return ChunkyButton(
          label: 'Continue',
          loading: _busy,
          onPressed: () => _run(() => _reg.submitToken(_token.text.trim())),
        );
      case Stages.email when _reg.emailSent:
        return ChunkyButton(
          label: 'I’ve confirmed it',
          loading: _busy,
          onPressed: () => _run(_reg.confirmEmail),
        );
      case Stages.email:
        return ChunkyButton(
          label: 'Send link',
          loading: _busy,
          onPressed: _sendEmail,
        );
      case null:
        return ChunkyButton(label: 'Continue', loading: true, onPressed: null);
      default:
        return ChunkyButton(
          label: _opened ? 'Continue' : 'Open the check',
          loading: _busy,
          onPressed: _opened
              ? () => _run(_reg.confirmFallback)
              : () => _openFallback(stage),
        );
    }
  }

  Widget _field({
    required TextEditingController controller,
    required String placeholder,
    required IconData icon,
    required ValueChanged<String> onSubmitted,
    TextInputType? keyboardType,
    String? autofill,
  }) {
    return CupertinoTextField(
      controller: controller,
      autofocus: true,
      autocorrect: false,
      keyboardType: keyboardType,
      autofillHints: autofill == null ? null : [autofill],
      placeholder: placeholder,
      textInputAction: TextInputAction.go,
      onChanged: (_) => setState(() {}),
      onSubmitted: onSubmitted,
      prefix: Padding(
        padding: const EdgeInsets.only(left: 14),
        child: Icon(
          icon,
          size: 20,
          color: CupertinoColors.secondaryLabel.resolveFrom(context),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(10, 16, 14, 16),
      style: const TextStyle(fontSize: 17),
      decoration: BoxDecoration(
        color: CupertinoColors.secondarySystemBackground.resolveFrom(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: PrismColors.cardBorder.resolveFrom(context),
          width: 2,
        ),
      ),
    );
  }
}
