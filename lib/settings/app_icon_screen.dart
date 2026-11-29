import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../services/app_icon.dart';
import '../state/app_state.dart';

class AppIconScreen extends StatelessWidget {
  const AppIconScreen({super.key});

  String get _note {
    if (Platform.isIOS) {
      return 'iOS confirms every icon change with a short message.';
    }
    if (Platform.isAndroid) {
      return 'Your home screen may take a moment to show the new icon.';
    }
    if (Platform.isMacOS) {
      return 'The Dock shows the new icon while Prism is open.';
    }
    return 'The window and taskbar show the new icon while Prism is open.';
  }

  @override
  Widget build(BuildContext context) {
    final state = PrismScope.of(context);
    final accent = state.accent;
    final secondary = CupertinoColors.secondaryLabel.resolveFrom(context);
    return CupertinoPageScaffold(
      navigationBar: const CupertinoNavigationBar(middle: Text('App Icon')),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
          children: [
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 18,
              runSpacing: 22,
              children: [
                for (final mood in AppIcon.moods)
                  _IconChoice(
                    asset: AppIcon.asset(accent.name, mood),
                    label: AppIcon.label(mood),
                    selected: state.iconMood == mood,
                    accent: accent.color,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      state.setIconMood(mood);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 28),
            Text(
              'The icon uses your accent color (${accent.name}). Change it under Appearance. $_note',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: secondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _IconChoice extends StatelessWidget {
  const _IconChoice({
    required this.asset,
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final String asset;
  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ring = selected
        ? (accent.computeLuminance() < 0.08
              ? CupertinoColors.label.resolveFrom(context)
              : accent)
        : const Color(0x00000000);
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 96,
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: ring, width: 3),
              ),
              child: Image.asset(asset, width: 84, height: 84),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: CupertinoColors.label.resolveFrom(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
