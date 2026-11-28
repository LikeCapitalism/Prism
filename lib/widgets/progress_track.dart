import 'package:cupertino_ui/cupertino_ui.dart';

import '../state/app_state.dart';

class ProgressTrack extends StatelessWidget {
  const ProgressTrack({super.key, required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    final accent = PrismScope.of(context).accent.color;
    return Semantics(
      label: 'Progress',
      value: '${(value * 100).round()} percent',
      child: Container(
        height: 16,
        decoration: BoxDecoration(
          color: CupertinoColors.systemGrey5.resolveFrom(context),
          borderRadius: BorderRadius.circular(8),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            return Align(
              alignment: Alignment.centerLeft,
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: value.clamp(0.0, 1.0)),
                duration: const Duration(milliseconds: 520),
                curve: Curves.easeOutBack,
                builder: (context, v, _) {
                  final width = (constraints.maxWidth * v).clamp(
                    v > 0 ? 16.0 : 0.0,
                    constraints.maxWidth,
                  );
                  return Container(
                    width: width,
                    height: 16,
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    alignment: Alignment.topCenter,
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                    child: Container(
                      height: 4,
                      decoration: BoxDecoration(
                        color: CupertinoColors.white.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}
