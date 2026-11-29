import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:matrix/encryption.dart';
import 'package:matrix/matrix.dart';

import '../onboarding/confetti.dart';
import '../state/app_state.dart';
import '../widgets/chunky_button.dart';
import '../widgets/prism_mascot.dart';

class VerificationScreen extends StatefulWidget {
  const VerificationScreen({super.key, required this.request});

  final KeyVerification request;

  static Future<void> open(BuildContext context, KeyVerification request) =>
      Navigator.of(context, rootNavigator: true).push(
        CupertinoPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) => VerificationScreen(request: request),
        ),
      );

  @override
  State<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends State<VerificationScreen> {
  final _key = TextEditingController();
  bool _busy = false;
  bool _methodChosen = false;

  KeyVerification get request => widget.request;

  @override
  void initState() {
    super.initState();
    request.onUpdate = () {
      if (!mounted) return;
      _chooseEmojiOnce();
      if (request.state == KeyVerificationState.done) {
        HapticFeedback.mediumImpact();
      }
      setState(() {});
    };
    _chooseEmojiOnce();
  }

  void _chooseEmojiOnce() {
    if (_methodChosen) return;
    if (request.state != KeyVerificationState.askChoice) return;
    if (!request.possibleMethods.contains(EventTypes.Sas)) return;
    _methodChosen = true;
    request.continueVerification(EventTypes.Sas);
  }

  @override
  void dispose() {
    request.onUpdate = null;
    _key.dispose();
    if (!request.isDone &&
        request.state != KeyVerificationState.error &&
        request.state != KeyVerificationState.done) {
      request.cancel('m.user');
    }
    super.dispose();
  }

  Future<void> _do(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _who {
    final me = request.client.userID;
    if (request.userId == me) {
      return 'your other device';
    }
    return request.userId;
  }

  @override
  Widget build(BuildContext context) {
    final accent = PrismScope.of(context).accent;
    final state = request.state;
    final secondary = CupertinoColors.secondaryLabel.resolveFrom(context);

    final (MascotMood mood, String title, String body) = switch (state) {
      KeyVerificationState.askAccept => (
        MascotMood.curious,
        'Verify?',
        'Verification request from $_who.',
      ),
      KeyVerificationState.askChoice || KeyVerificationState.waitingAccept => (
        MascotMood.curious,
        'Waiting…',
        'Accept the request on $_who.',
      ),
      KeyVerificationState.waitingSas => (
        MascotMood.curious,
        'Almost there…',
        'Waiting for $_who to confirm.',
      ),
      KeyVerificationState.askSas => (
        MascotMood.happy,
        'Compare emojis',
        'Check that $_who shows these emojis in the same order.',
      ),
      KeyVerificationState.askSSSS => (
        MascotMood.happy,
        'Unlock with your recovery key',
        'Enter your recovery key to share your encryption keys with this device. You can also skip this.',
      ),
      KeyVerificationState.done => (
        MascotMood.excited,
        'Verified!',
        'Encrypted messages are now trusted between these devices.',
      ),
      KeyVerificationState.error => (
        MascotMood.sad,
        'Verification stopped',
        request.canceledReason ?? 'The other side cancelled.',
      ),
      _ => (MascotMood.curious, 'Verifying…', ''),
    };

    return CupertinoPageScaffold(
      navigationBar: CupertinoNavigationBar(
        middle: const Text('Verification'),
        leading: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            state == KeyVerificationState.done ||
                    state == KeyVerificationState.error
                ? 'Close'
                : 'Cancel',
          ),
        ),
      ),
      child: Stack(
        children: [
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Column(
                    children: [
                      PrismMascot(color: accent.color, size: 110, mood: mood),
                      const SizedBox(height: 20),
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: CupertinoColors.label.resolveFrom(context),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        body,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 16, color: secondary),
                      ),
                      const SizedBox(height: 28),
                      ..._content(state, accent.color),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (state == KeyVerificationState.done)
            const Positioned.fill(child: ConfettiBurst()),
        ],
      ),
    );
  }

  List<Widget> _content(KeyVerificationState state, Color accent) {
    switch (state) {
      case KeyVerificationState.askAccept:
        return [
          ChunkyButton(
            label: 'Start Verifying',
            loading: _busy,
            onPressed: () => _do(request.acceptVerification),
          ),
          const SizedBox(height: 12),
          ChunkyButton(
            label: 'Decline',
            style: ChunkyStyle.outline,
            onPressed: _busy
                ? null
                : () => _do(() async {
                    await request.rejectVerification();
                    if (mounted) Navigator.of(context).pop();
                  }),
          ),
        ];
      case KeyVerificationState.askSas:
        final emojis = request.sasEmojis;
        return [
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 14,
            children: [
              for (final e in emojis)
                SizedBox(
                  width: 76,
                  child: Column(
                    children: [
                      Text(e.emoji, style: const TextStyle(fontSize: 40)),
                      const SizedBox(height: 4),
                      Text(
                        e.name,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: CupertinoColors.secondaryLabel.resolveFrom(
                            context,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 28),
          ChunkyButton(
            label: 'They Match',
            loading: _busy,
            onPressed: () => _do(request.acceptSas),
          ),
          const SizedBox(height: 12),
          ChunkyButton(
            label: 'They Don’t Match',
            style: ChunkyStyle.outline,
            color: CupertinoColors.systemRed,
            onPressed: _busy ? null : () => _do(request.rejectSas),
          ),
        ];
      case KeyVerificationState.askSSSS:
        return [
          CupertinoTextField(
            controller: _key,
            obscureText: true,
            placeholder: 'Recovery key or passphrase',
            padding: const EdgeInsets.all(14),
          ),
          const SizedBox(height: 16),
          ChunkyButton(
            label: 'Unlock',
            loading: _busy,
            onPressed: () =>
                _do(() => request.openSSSS(keyOrPassphrase: _key.text.trim())),
          ),
          const SizedBox(height: 12),
          ChunkyButton(
            label: 'Skip',
            style: ChunkyStyle.outline,
            onPressed: _busy
                ? null
                : () => _do(() => request.openSSSS(skip: true)),
          ),
        ];
      case KeyVerificationState.done:
      case KeyVerificationState.error:
        return [
          ChunkyButton(
            label: 'Done',
            onPressed: () => Navigator.of(context).pop(),
          ),
        ];
      default:
        return [const CupertinoActivityIndicator(radius: 14)];
    }
  }
}
