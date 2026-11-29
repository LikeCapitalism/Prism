import 'dart:typed_data';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:matrix/matrix.dart';

class PendingFile {
  const PendingFile({required this.bytes, required this.name, this.mimeType});

  final Uint8List bytes;
  final String name;
  final String? mimeType;
}

Future<void> sendFile(
  Room room,
  PendingFile file, {
  String? threadRootEventId,
}) async {
  final matrixFile = MatrixFile.fromMimeType(
    bytes: file.bytes,
    name: file.name,
    mimeType: file.mimeType,
  );
  if (matrixFile is MatrixImageFile) {
    final image = await MatrixImageFile.create(
      bytes: file.bytes,
      name: file.name,
      mimeType: matrixFile.mimeType,
      nativeImplementations: room.client.nativeImplementations,
    );
    await room.sendFileEvent(
      image,
      shrinkImageMaxDimension: 1600,
      threadRootEventId: threadRootEventId,
    );
  } else {
    await room.sendFileEvent(matrixFile, threadRootEventId: threadRootEventId);
  }
}

bool _isImage(PendingFile f) {
  final mime = f.mimeType ?? '';
  if (mime.startsWith('image/')) return true;
  final lower = f.name.toLowerCase();
  return const [
    '.png',
    '.jpg',
    '.jpeg',
    '.gif',
    '.webp',
    '.heic',
  ].any(lower.endsWith);
}

Future<void> confirmAndSend(
  BuildContext context,
  Room room,
  List<PendingFile> files, {
  String? threadRootEventId,
}) async {
  if (files.isEmpty) return;
  final preview = files.where(_isImage).firstOrNull;
  final name = room.getLocalizedDisplayname();
  final confirmed = await showCupertinoDialog<bool>(
    context: context,
    builder: (dialog) => CupertinoAlertDialog(
      title: Text(
        files.length == 1
            ? 'Send to $name?'
            : 'Send ${files.length} files to $name?',
      ),
      content: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: preview != null
            ? ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 220),
                  child: Image.memory(preview.bytes, fit: BoxFit.contain),
                ),
              )
            : Text(files.map((f) => f.name).join('\n')),
      ),
      actions: [
        CupertinoDialogAction(
          onPressed: () => Navigator.pop(dialog, false),
          child: const Text('Cancel'),
        ),
        CupertinoDialogAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(dialog, true),
          child: const Text('Send'),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  for (final file in files) {
    await sendFile(room, file, threadRootEventId: threadRootEventId);
  }
}
