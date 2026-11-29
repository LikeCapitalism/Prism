import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:matrix/encryption.dart';
import 'package:matrix/matrix.dart';

import '../state/app_state.dart';
import '../widgets/chunky_button.dart';
import '../widgets/prism_mascot.dart';

Future<bool> setUpRecovery(BuildContext context, Client client) async {
  final go = await showCupertinoDialog<bool>(
    context: context,
    builder: (dialog) => CupertinoAlertDialog(
      title: const Text('Set Up Recovery'),
      content: const Text(
        'Prism backs up the keys to your encrypted messages and gives you a recovery key. With it, any new device can read your old messages.',
      ),
      actions: [
        CupertinoDialogAction(
          onPressed: () => Navigator.pop(dialog, false),
          child: const Text('Not Now'),
        ),
        CupertinoDialogAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(dialog, true),
          child: const Text('Continue'),
        ),
      ],
    ),
  );
  if (go != true || !context.mounted) return false;
  final navigator = Navigator.of(context, rootNavigator: true);
  showCupertinoDialog<void>(
    context: context,
    builder: (_) => const CupertinoAlertDialog(
      title: Text('Setting up…'),
      content: Padding(
        padding: EdgeInsets.only(top: 12),
        child: CupertinoActivityIndicator(),
      ),
    ),
  );
  String? key;
  Object? error;
  try {
    key = await client.initCryptoIdentity();
  } catch (e) {
    error = e;
  }
  navigator.pop();
  if (!context.mounted) return false;
  if (key == null) {
    await showCupertinoDialog<void>(
      context: context,
      builder: (dialog) => CupertinoAlertDialog(
        title: const Text('Couldn’t set up recovery'),
        content: Text(error?.toString() ?? 'Please try again.'),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(dialog),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    return false;
  }
  await navigator.push(
    CupertinoPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => RecoveryKeyScreen(recoveryKey: key!),
    ),
  );
  return true;
}

class RecoveryKeyScreen extends StatefulWidget {
  const RecoveryKeyScreen({super.key, required this.recoveryKey});

  final String recoveryKey;

  @override
  State<RecoveryKeyScreen> createState() => _RecoveryKeyScreenState();
}

class _RecoveryKeyScreenState extends State<RecoveryKeyScreen> {
  bool _copied = false;

  @override
  Widget build(BuildContext context) {
    final accent = PrismScope.of(context).accent;
    final secondary = CupertinoColors.secondaryLabel.resolveFrom(context);
    return CupertinoPageScaffold(
      navigationBar: const CupertinoNavigationBar(
        middle: Text('Recovery Key'),
        automaticallyImplyLeading: false,
      ),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                children: [
                  PrismMascot(
                    color: accent.color,
                    size: 96,
                    mood: MascotMood.excited,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Save your recovery key',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: CupertinoColors.label.resolveFrom(context),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Keep it in a password manager. You need it to read old messages on a new device. Prism can’t show it again.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 15, color: secondary),
                  ),
                  const SizedBox(height: 24),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: CupertinoColors.secondarySystemBackground
                          .resolveFrom(context),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      widget.recoveryKey,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Menlo',
                        fontFamilyFallback: const [
                          'SF Mono',
                          'Consolas',
                          'monospace',
                        ],
                        fontSize: 17,
                        height: 1.5,
                        color: CupertinoColors.label.resolveFrom(context),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  ChunkyButton(
                    label: _copied ? 'Copied' : 'Copy Recovery Key',
                    icon: _copied
                        ? CupertinoIcons.checkmark_alt
                        : CupertinoIcons.doc_on_clipboard,
                    onPressed: () {
                      Clipboard.setData(
                        ClipboardData(text: widget.recoveryKey),
                      );
                      HapticFeedback.lightImpact();
                      setState(() => _copied = true);
                    },
                  ),
                  const SizedBox(height: 12),
                  ChunkyButton(
                    label: 'I’ve Saved It',
                    style: ChunkyStyle.outline,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
