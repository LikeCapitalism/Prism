import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:matrix/matrix.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../state/app_state.dart';
import 'chunky_button.dart';

bool get canScanQr => Platform.isIOS || Platform.isAndroid || Platform.isMacOS;

String matrixToLink(String id) => 'https://matrix.to/#/$id';

String? idFromScan(String raw) {
  final text = raw.trim();
  final link = RegExp(r'matrix\.to/#/([@#!][^?\s]+)').firstMatch(text);
  if (link != null) return Uri.decodeComponent(link.group(1)!);
  final uri = RegExp(r'^matrix:(u|r|roomid)/([^?\s]+)').firstMatch(text);
  if (uri != null) {
    final prefix = switch (uri.group(1)) {
      'u' => '@',
      'r' => '#',
      _ => '!',
    };
    return '$prefix${Uri.decodeComponent(uri.group(2)!)}';
  }
  if (RegExp(r'^[@#!][^:\s]+:[^\s]+$').hasMatch(text)) return text;
  return null;
}

Future<void> scanAndOpen(
  BuildContext context, {
  required Client client,
  required void Function(String roomId) onOpen,
}) async {
  final id = await QrScanScreen.scan(context);
  if (id == null || !context.mounted) return;
  if (id == client.userID) {
    await _message(context, 'That’s you', 'Scan someone else’s code to chat.');
    return;
  }
  final navigator = Navigator.of(context, rootNavigator: true);
  showCupertinoDialog<void>(
    context: context,
    builder: (_) => const CupertinoAlertDialog(
      title: Text('Opening…'),
      content: Padding(
        padding: EdgeInsets.only(top: 12),
        child: CupertinoActivityIndicator(),
      ),
    ),
  );
  try {
    final String roomId;
    if (id.startsWith('@')) {
      roomId = await client.startDirectChat(id);
    } else {
      roomId = await client.joinRoom(id);
      await client.waitForRoomInSync(roomId, join: true);
    }
    navigator.pop();
    onOpen(roomId);
  } on MatrixException catch (e) {
    navigator.pop();
    if (context.mounted) {
      await _message(context, 'Couldn’t open $id', e.errorMessage);
    }
  } catch (e) {
    navigator.pop();
    if (context.mounted) {
      await _message(context, 'Couldn’t open $id', e.toString());
    }
  }
}

Future<void> _message(BuildContext context, String title, String body) =>
    showCupertinoDialog<void>(
      context: context,
      builder: (dialog) => CupertinoAlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(dialog),
            child: const Text('OK'),
          ),
        ],
      ),
    );

class MyQrScreen extends StatelessWidget {
  const MyQrScreen({super.key, required this.userId, required this.name});

  final String userId;
  final String name;

  @override
  Widget build(BuildContext context) {
    final link = matrixToLink(userId);
    return CupertinoPageScaffold(
      navigationBar: const CupertinoNavigationBar(
        middle: Text('My QR Code'),
        previousPageTitle: 'Settings',
      ),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFFFF),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: QrImageView(
                    data: link,
                    size: 240,
                    backgroundColor: const Color(0xFFFFFFFF),
                    eyeStyle: const QrEyeStyle(
                      eyeShape: QrEyeShape.circle,
                      color: Color(0xFF000000),
                    ),
                    dataModuleStyle: const QrDataModuleStyle(
                      dataModuleShape: QrDataModuleShape.circle,
                      color: Color(0xFF000000),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  name,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: CupertinoColors.label.resolveFrom(context),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  userId,
                  style: TextStyle(
                    fontSize: 15,
                    color: CupertinoColors.secondaryLabel.resolveFrom(context),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Anyone with a Matrix app can scan this to message you.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: CupertinoColors.secondaryLabel.resolveFrom(context),
                  ),
                ),
                const SizedBox(height: 16),
                if (canScanQr) ...[
                  SizedBox(
                    width: 260,
                    child: ChunkyButton(
                      label: 'Scan a Code',
                      icon: CupertinoIcons.qrcode_viewfinder,
                      onPressed: () {
                        final state = PrismScope.read(context);
                        scanAndOpen(
                          context,
                          client: state.client,
                          onOpen: state.openRoom,
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 4),
                ],
                CupertinoButton(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: link));
                    HapticFeedback.lightImpact();
                  },
                  child: const Text('Copy Link'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class QrScanScreen extends StatefulWidget {
  const QrScanScreen({super.key});

  static Future<String?> scan(BuildContext context) =>
      Navigator.of(context, rootNavigator: true).push<String>(
        CupertinoPageRoute(
          fullscreenDialog: true,
          builder: (_) => const QrScanScreen(),
        ),
      );

  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  final _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
  );
  bool _done = false;
  String? _hint;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    for (final code in capture.barcodes) {
      final raw = code.rawValue;
      if (raw == null) continue;
      final id = idFromScan(raw);
      if (id != null) {
        _done = true;
        HapticFeedback.mediumImpact();
        Navigator.of(context).pop(id);
        return;
      }
      setState(() => _hint = 'That isn’t a Matrix code.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: const Color(0xFF000000),
      navigationBar: CupertinoNavigationBar(
        backgroundColor: const Color(0xCC000000),
        brightness: Brightness.dark,
        middle: const Text(
          'Scan QR Code',
          style: TextStyle(color: Color(0xFFFFFFFF)),
        ),
        leading: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(
            'Cancel',
            style: TextStyle(color: Color(0xFFFFFFFF)),
          ),
        ),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: MobileScanner(
              controller: _controller,
              onDetect: _onDetect,
              errorBuilder: (context, error) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(
                    'Camera unavailable. Allow camera access for Prism in Settings.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Color(0xFFFFFFFF)),
                  ),
                ),
              ),
            ),
          ),
          Center(
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: const Color(0xFFFFFFFF), width: 3),
              ),
            ),
          ),
          Positioned(
            left: 24,
            right: 24,
            bottom: 60,
            child: Text(
              _hint ?? 'Point the camera at a Matrix QR code.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFFFFFFFF), fontSize: 16),
            ),
          ),
        ],
      ),
    );
  }
}
