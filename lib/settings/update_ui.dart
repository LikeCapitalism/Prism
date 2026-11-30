import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';

import '../services/update_service.dart';
import '../state/app_state.dart';
import '../theme/palette.dart';

bool _showing = false;

Future<void> showUpdatePrompt(AppState state) async {
  final updates = state.updates;
  final context = state.navigatorKey.currentContext;
  if (_showing || context == null || !context.mounted) return;
  if (!state.onboarded || state.locked) return;
  final version = updates.latestVersion ?? '';
  final (
    String title,
    String body,
    String action,
    VoidCallback onAction,
  ) = switch (updates.status) {
    UpdateStatus.ready when Platform.isAndroid => (
      'Update Ready',
      'Prism $version is downloaded. Install it now?',
      'Install',
      () => updates.install(),
    ),
    UpdateStatus.ready when Platform.isMacOS => (
      'Prism $version Downloaded',
      'It’s in your Downloads folder. Quit Prism and move the new version into Applications to replace this one.',
      'Show in Finder',
      () => updates.install(),
    ),
    UpdateStatus.ready => (
      'Restart to Update',
      state.autoUpdate
          ? 'Prism $version is ready. Restart now, or it installs the next time you open Prism.'
          : 'Prism $version is ready. Restart now to install it.',
      'Restart',
      () => updates.install(),
    ),
    UpdateStatus.available when UpdateService.canInstall => (
      'Prism $version Is Available',
      'You have ${UpdateService.currentVersion}. Download and install the update?',
      'Update',
      () => updates.download(),
    ),
    UpdateStatus.available => (
      'Prism $version Is Available',
      'You have ${UpdateService.currentVersion}. Get the new version from the release page.',
      'View',
      () => updates.openReleasePage(),
    ),
    _ => ('', '', '', () {}),
  };
  if (title.isEmpty) return;
  _showing = true;
  try {
    final go = await showCupertinoDialog<bool>(
      context: context,
      builder: (dialog) => CupertinoAlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Later'),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (go == true) onAction();
  } finally {
    _showing = false;
  }
}

class UpdateSection extends StatelessWidget {
  const UpdateSection({super.key});

  static String get _footer {
    if (!UpdateService.enabled) {
      return 'Updates work in release builds of Prism.';
    }
    if (Platform.isAndroid) {
      return 'Prism downloads new versions in the background. Android asks you to confirm each install.';
    }
    if (Platform.isMacOS) {
      return 'Prism downloads new versions to your Downloads folder. Move the new version into Applications to finish.';
    }
    if (Platform.isIOS) {
      return 'Prism lets you know when a new version is out.';
    }
    return 'With automatic updates, Prism downloads new versions in the background and installs them when you restart.';
  }

  @override
  Widget build(BuildContext context) {
    final state = PrismScope.of(context);
    final secondary = CupertinoColors.secondaryLabel.resolveFrom(context);
    return ListenableBuilder(
      listenable: state.updates,
      builder: (context, _) {
        final updates = state.updates;
        final version = updates.latestVersion ?? '';
        final (
          String label,
          String? info,
          VoidCallback? onTap,
        ) = switch (updates.status) {
          _ when !UpdateService.enabled => (
            'Check for Updates',
            'Unavailable',
            null,
          ),
          UpdateStatus.checking => ('Checking…', null, null),
          UpdateStatus.upToDate => (
            'Check for Updates',
            'Up to date',
            () => updates.check(userInitiated: true),
          ),
          UpdateStatus.available => (
            UpdateService.canInstall
                ? 'Download Prism $version'
                : 'View Prism $version',
            null,
            UpdateService.canInstall
                ? updates.download
                : updates.openReleasePage,
          ),
          UpdateStatus.downloading => (
            'Downloading Prism $version',
            '${(updates.progress * 100).round()}%',
            null,
          ),
          UpdateStatus.ready => (
            Platform.isAndroid
                ? 'Install Prism $version'
                : Platform.isMacOS
                ? 'Show Prism $version in Finder'
                : 'Restart to Update',
            null,
            () => updates.install(),
          ),
          UpdateStatus.failed => (
            'Try Again',
            updates.error,
            () => updates.check(userInitiated: true),
          ),
          UpdateStatus.idle => (
            'Check for Updates',
            null,
            () => updates.check(userInitiated: true),
          ),
        };
        return CupertinoListSection.insetGrouped(
          header: const Text('UPDATES'),
          footer: Text(
            _footer,
            style: TextStyle(color: secondary, fontSize: 13),
          ),
          children: [
            CupertinoListTile(
              title: const Text('Version'),
              additionalInfo: Text(UpdateService.currentVersion),
            ),
            if (UpdateService.canInstall)
              CupertinoListTile(
                title: const Text('Automatic Updates'),
                trailing: CupertinoSwitch(
                  value: state.autoUpdate,
                  activeTrackColor: PrismColors.success,
                  onChanged: state.setAutoUpdate,
                ),
              ),
            CupertinoListTile(
              title: Text(
                label,
                style: TextStyle(
                  color: onTap == null
                      ? secondary
                      : CupertinoTheme.of(context).primaryColor,
                ),
              ),
              additionalInfo: info == null
                  ? null
                  : ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 160),
                      child: Text(info, overflow: TextOverflow.ellipsis),
                    ),
              trailing:
                  updates.status == UpdateStatus.checking ||
                      updates.status == UpdateStatus.downloading
                  ? const CupertinoActivityIndicator()
                  : null,
              onTap: onTap,
            ),
          ],
        );
      },
    );
  }
}
