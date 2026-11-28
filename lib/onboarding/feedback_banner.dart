import 'package:cupertino_ui/cupertino_ui.dart';

import '../theme/palette.dart';
import '../widgets/chunky_button.dart';

class FeedbackBanner extends StatelessWidget {
  const FeedbackBanner({
    super.key,
    required this.correct,
    required this.detail,
    required this.onContinue,
  });

  final bool correct;
  final String detail;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final tone = correct ? PrismColors.success : PrismColors.danger;
    final soft = Color.alphaBlend(
      tone.withValues(alpha: 0.1),
      CupertinoColors.systemBackground.resolveFrom(context),
    );
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: soft,
          border: Border(
            top: BorderSide(color: tone.withValues(alpha: 0.35), width: 1),
          ),
        ),
        padding: EdgeInsets.fromLTRB(
          20,
          18,
          20,
          18 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: tone,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        correct
                            ? CupertinoIcons.checkmark_alt
                            : CupertinoIcons.xmark,
                        color: const Color(0xFFFFFFFF),
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      correct ? 'Nicely done!' : 'Not quite',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: tone,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  detail,
                  style: TextStyle(
                    fontSize: 16,
                    height: 1.3,
                    color: CupertinoColors.secondaryLabel.resolveFrom(context),
                  ),
                ),
                const SizedBox(height: 16),
                ChunkyButton(
                  label: correct ? 'Continue' : 'Got it',
                  color: tone,
                  onPressed: onContinue,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
