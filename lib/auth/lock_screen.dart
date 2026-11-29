import 'package:cupertino_ui/cupertino_ui.dart';

import '../services/app_lock.dart';
import '../state/app_state.dart';
import '../widgets/biometric_glyph.dart';
import '../widgets/chunky_button.dart';
import '../widgets/prism_mascot.dart';

class LockScreen extends StatefulWidget {
  const LockScreen({super.key});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  BiometricKind _kind = BiometricKind.generic;
  bool _busy = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    AppLock.available().then((kind) {
      if (!mounted) return;
      if (kind == null) {
        PrismScope.read(context).unlock();
        return;
      }
      setState(() => _kind = kind);
      _unlock();
    });
  }

  Future<void> _unlock() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    final ok = await AppLock.authenticate('Unlock Prism to see your chats');
    if (!mounted) return;
    if (ok) {
      PrismScope.read(context).unlock();
    } else {
      setState(() {
        _busy = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = PrismScope.of(context).accent;
    final label = AppLock.label(_kind);
    return CupertinoPageScaffold(
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Column(
                children: [
                  const Spacer(flex: 3),
                  PrismMascot(
                    color: accent.color,
                    size: 120,
                    mood: _failed ? MascotMood.sad : MascotMood.happy,
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Prism is locked',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: CupertinoColors.label.resolveFrom(context),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _failed
                        ? 'That didn’t work. Try again.'
                        : 'Use $label to open your chats.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16,
                      color: CupertinoColors.secondaryLabel.resolveFrom(
                        context,
                      ),
                    ),
                  ),
                  const SizedBox(height: 32),
                  BiometricGlyph(kind: _kind, color: accent.color, size: 56),
                  const Spacer(flex: 4),
                  ChunkyButton(
                    label: 'Unlock with $label',
                    loading: _busy,
                    onPressed: _unlock,
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
