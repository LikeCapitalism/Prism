import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:url_launcher/url_launcher.dart';

abstract final class UiaHandler {
  static final Set<UiaRequest> _open = {};

  static Future<void> handle(
    BuildContext context,
    Client client,
    UiaRequest uia,
  ) async {
    if (uia.state != UiaRequestState.waitForUser) return;
    if (!_open.add(uia)) return;
    try {
      if (uia.nextStages.contains(AuthenticationTypes.password)) {
        final password = await _askPassword(context);
        if (password == null) {
          uia.cancel();
          return;
        }
        await uia.completeStage(
          AuthenticationPassword(
            session: uia.session,
            password: password,
            identifier: AuthenticationUserIdentifier(user: client.userID!),
          ),
        );
        return;
      }
      if (uia.nextStages.isEmpty) {
        uia.cancel();
        return;
      }
      final done = await _finishOnWeb(context, client, uia);
      if (done) {
        await uia.completeStage(AuthenticationData(session: uia.session));
      } else {
        uia.cancel();
      }
    } catch (e) {
      Logs().w('Confirmation failed', e);
    } finally {
      _open.remove(uia);
    }
  }

  static Future<String?> _askPassword(BuildContext context) async {
    final controller = TextEditingController();
    final password = await showCupertinoDialog<String>(
      context: context,
      builder: (dialog) => CupertinoAlertDialog(
        title: const Text('Confirm It’s You'),
        content: Column(
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('Enter your password to continue.'),
            ),
            CupertinoTextField(
              controller: controller,
              autofocus: true,
              obscureText: true,
              placeholder: 'Password',
              onSubmitted: (v) => Navigator.pop(dialog, v),
            ),
          ],
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(dialog, controller.text),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (password == null || password.isEmpty) return null;
    return password;
  }

  static Future<bool> _finishOnWeb(
    BuildContext context,
    Client client,
    UiaRequest uia,
  ) async {
    final stage = uia.nextStages.first;
    Uri? target;
    try {
      final metadata = await client.getAuthMetadata();
      final manage = metadata.accountManagementUri;
      if (manage != null && stage.contains('cross_signing_reset')) {
        target = manage.replace(
          queryParameters: {
            ...manage.queryParameters,
            'action': 'org.matrix.cross_signing_reset',
          },
        );
      }
    } catch (_) {}
    final base = client.homeserver;
    if (target == null && base != null) {
      target = base.replace(
        path:
            '${base.path.replaceAll(RegExp(r'/+$'), '')}/_matrix/client/v3/auth/${Uri.encodeComponent(stage)}/fallback/web',
        queryParameters: {'session': uia.session ?? ''},
      );
    }
    if (target == null) return false;
    await launchUrl(
      target,
      mode: Platform.isIOS || Platform.isAndroid
          ? LaunchMode.inAppBrowserView
          : LaunchMode.externalApplication,
    );
    if (!context.mounted) return false;
    final done = await showCupertinoDialog<bool>(
      context: context,
      builder: (dialog) => CupertinoAlertDialog(
        title: const Text('Finish in the Browser'),
        content: const Text(
          'Confirm it’s you on the page that opened, then come back.',
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Done'),
          ),
        ],
      ),
    );
    return done == true;
  }
}
