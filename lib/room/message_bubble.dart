import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:matrix/matrix.dart';

import '../state/app_state.dart';
import '../theme/palette.dart';
import '../utils/format.dart';
import '../widgets/avatar.dart';

class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.event,
    required this.timeline,
    required this.own,
    required this.joinsAbove,
    required this.joinsBelow,
    required this.showSender,
  });

  final Event event;
  final Timeline timeline;
  final bool own;
  final bool joinsAbove;
  final bool joinsBelow;
  final bool showSender;

  @override
  Widget build(BuildContext context) {
    final accent = PrismScope.of(context).accent;
    final display = event.getDisplayEvent(timeline);
    final sender = event.senderFromMemoryOrFallback;
    final maxWidth = MediaQuery.sizeOf(context).width.clamp(0, 900) * 0.72;
    final failed = event.status.isError;
    final sending = event.status.isSending;

    const big = Radius.circular(18);
    const small = Radius.circular(5);
    final radius = own
        ? BorderRadius.only(
            topLeft: big,
            bottomLeft: big,
            topRight: joinsAbove ? small : big,
            bottomRight: joinsBelow ? small : big,
          )
        : BorderRadius.only(
            topRight: big,
            bottomRight: big,
            topLeft: joinsAbove ? small : big,
            bottomLeft: joinsBelow ? small : big,
          );

    final isMedia =
        !display.redacted &&
        (display.messageType == MessageTypes.Image ||
            display.type == EventTypes.Sticker);

    final bubbleColor = isMedia
        ? const Color(0x00000000)
        : own
        ? accent.color
        : PrismColors.incomingBubble.resolveFrom(context);
    final textColor = own
        ? CupertinoColors.white
        : CupertinoColors.label.resolveFrom(context);

    final bubble = Container(
      constraints: BoxConstraints(maxWidth: maxWidth.toDouble()),
      padding: isMedia
          ? EdgeInsets.zero
          : const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
      decoration: BoxDecoration(color: bubbleColor, borderRadius: radius),
      child: isMedia
          ? ClipRRect(
              borderRadius: radius,
              child: _ImageContent(event: display),
            )
          : _TextContent(
              event: display,
              color: textColor,
              edited: !identical(display, event),
            ),
    );

    final showAvatar = !own && showSender;
    final avatarSlot = !own && !timeline.room.isDirectChat;

    return Padding(
      padding: EdgeInsets.only(left: 10, right: 10, top: joinsAbove ? 1.5 : 8),
      child: Column(
        crossAxisAlignment: own
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          if (showSender && !own && !timeline.room.isDirectChat && !joinsAbove)
            Padding(
              padding: EdgeInsets.only(left: avatarSlot ? 50 : 12, bottom: 2),
              child: Text(
                sender.calcDisplayname(),
                style: TextStyle(
                  fontSize: 12,
                  color: CupertinoColors.secondaryLabel.resolveFrom(context),
                ),
              ),
            ),
          Row(
            mainAxisAlignment: own
                ? MainAxisAlignment.end
                : MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (avatarSlot)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: !joinsBelow && showAvatar
                      ? PrismAvatar(
                          name: sender.calcDisplayname(),
                          mxc: sender.avatarUrl,
                          client: timeline.room.client,
                          size: 30,
                        )
                      : const SizedBox(width: 30),
                ),
              Flexible(
                child: GestureDetector(
                  onLongPress: () => _menu(context, display),
                  onSecondaryTap: () => _menu(context, display),
                  child: Opacity(opacity: sending ? 0.6 : 1, child: bubble),
                ),
              ),
              if (failed)
                CupertinoButton(
                  padding: const EdgeInsets.only(left: 6),
                  minimumSize: const Size(28, 28),
                  onPressed: () => _failedMenu(context),
                  child: const Icon(
                    CupertinoIcons.exclamationmark_circle_fill,
                    color: CupertinoColors.systemRed,
                    semanticLabel: 'Not delivered',
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  void _failedMenu(BuildContext context) {
    showCupertinoModalPopup<void>(
      context: context,
      builder: (sheet) => CupertinoActionSheet(
        title: const Text('Message not delivered'),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(sheet);
              event.sendAgain();
            },
            child: const Text('Try Again'),
          ),
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () {
              Navigator.pop(sheet);
              event.cancelSend();
            },
            child: const Text('Delete'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(sheet),
          child: const Text('Cancel'),
        ),
      ),
    );
  }

  void _menu(BuildContext context, Event display) {
    if (display.redacted) return;
    HapticFeedback.mediumImpact();
    final canDelete = event.status.isSent && event.canRedact;
    showCupertinoModalPopup<void>(
      context: context,
      builder: (sheet) => CupertinoActionSheet(
        message: Text(
          '${event.senderFromMemoryOrFallback.calcDisplayname()} · ${PrismFormat.dayHeader(event.originServerTs)}',
        ),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(sheet);
              Clipboard.setData(
                ClipboardData(
                  text: display.calcLocalizedBody(
                    PrismFormat.i18n,
                    hideReply: true,
                    plaintextBody: true,
                  ),
                ),
              );
            },
            child: const Text('Copy'),
          ),
          if (canDelete)
            CupertinoActionSheetAction(
              isDestructiveAction: true,
              onPressed: () {
                Navigator.pop(sheet);
                event.redactEvent();
              },
              child: const Text('Delete for Everyone'),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(sheet),
          child: const Text('Cancel'),
        ),
      ),
    );
  }
}

class _TextContent extends StatelessWidget {
  const _TextContent({
    required this.event,
    required this.color,
    required this.edited,
  });

  final Event event;
  final Color color;
  final bool edited;

  @override
  Widget build(BuildContext context) {
    final muted = color.withValues(alpha: 0.7);

    if (event.redacted) {
      return _iconLine(CupertinoIcons.trash, 'Message deleted', muted);
    }
    if (event.type == EventTypes.Encrypted) {
      return _iconLine(
        CupertinoIcons.lock_fill,
        'Waiting for this message. It will appear once the keys arrive.',
        muted,
      );
    }

    final body = event.calcLocalizedBody(
      PrismFormat.i18n,
      hideReply: true,
      hideEdit: true,
      plaintextBody: true,
    );

    final type = event.messageType;
    if (type == MessageTypes.File ||
        type == MessageTypes.Audio ||
        type == MessageTypes.Video) {
      final icon = switch (type) {
        MessageTypes.Audio => CupertinoIcons.waveform,
        MessageTypes.Video => CupertinoIcons.film,
        _ => CupertinoIcons.doc_fill,
      };
      return _iconLine(icon, body, color, bold: true);
    }

    return Text.rich(
      TextSpan(
        children: [
          if (type == MessageTypes.Emote)
            TextSpan(
              text: '${event.senderFromMemoryOrFallback.calcDisplayname()} ',
              style: const TextStyle(fontStyle: FontStyle.italic),
            ),
          TextSpan(text: body),
          if (edited)
            TextSpan(
              text: '  edited',
              style: TextStyle(fontSize: 12, color: muted),
            ),
        ],
      ),
      style: TextStyle(
        fontSize: 17,
        height: 1.28,
        color: type == MessageTypes.Notice ? muted : color,
        fontStyle: type == MessageTypes.Emote ? FontStyle.italic : null,
      ),
    );
  }

  Widget _iconLine(
    IconData icon,
    String text,
    Color color, {
    bool bold = false,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            style: TextStyle(
              fontSize: bold ? 16 : 15,
              color: color,
              fontWeight: bold ? FontWeight.w600 : null,
              fontStyle: bold ? null : FontStyle.italic,
            ),
          ),
        ),
      ],
    );
  }
}

class _ImageContent extends StatefulWidget {
  const _ImageContent({required this.event});

  final Event event;

  @override
  State<_ImageContent> createState() => _ImageContentState();
}

class _ImageContentState extends State<_ImageContent> {
  static final _cache = <String, Future<Uint8List>>{};
  late Future<Uint8List> _bytes;

  @override
  void initState() {
    super.initState();
    _bytes = _load();
  }

  Future<Uint8List> _load() =>
      _cache.putIfAbsent(widget.event.eventId, () async {
        final file = await widget.event.downloadAndDecryptAttachment(
          getThumbnail: widget.event.hasThumbnail,
        );
        return file.bytes;
      });

  Size get _size {
    final info = widget.event.infoMap;
    final w = (info['w'] as num?)?.toDouble() ?? 240;
    final h = (info['h'] as num?)?.toDouble() ?? 180;
    const max = 260.0;
    final scale = (max / (w > h ? w : h)).clamp(0.0, 1.0);
    return Size(
      (w * scale).clamp(120, max).toDouble(),
      (h * scale).clamp(80, max).toDouble(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = _size;
    return FutureBuilder<Uint8List>(
      future: _bytes,
      builder: (context, snapshot) {
        final placeholder = Container(
          width: size.width,
          height: size.height,
          color: CupertinoColors.systemGrey5.resolveFrom(context),
          alignment: Alignment.center,
          child: snapshot.hasError
              ? Icon(
                  CupertinoIcons.photo,
                  color: CupertinoColors.systemGrey.resolveFrom(context),
                )
              : const CupertinoActivityIndicator(),
        );
        final data = snapshot.data;
        if (data == null) return placeholder;
        return GestureDetector(
          onTap: () => Navigator.of(context, rootNavigator: true).push(
            CupertinoPageRoute<void>(
              fullscreenDialog: true,
              builder: (_) => _ImageViewer(event: widget.event, preview: data),
            ),
          ),
          child: Image.memory(
            data,
            width: size.width,
            height: size.height,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            semanticLabel: widget.event.body,
          ),
        );
      },
    );
  }
}

class _ImageViewer extends StatelessWidget {
  const _ImageViewer({required this.event, required this.preview});

  final Event event;
  final Uint8List preview;

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: CupertinoColors.black,
      navigationBar: CupertinoNavigationBar(
        backgroundColor: const Color(0xCC000000),
        brightness: Brightness.dark,
        middle: Text(
          event.body,
          style: const TextStyle(color: CupertinoColors.white),
        ),
        leading: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(
            'Done',
            style: TextStyle(color: CupertinoColors.white),
          ),
        ),
      ),
      child: Center(
        child: InteractiveViewer(
          maxScale: 5,
          child: FutureBuilder<MatrixFile>(
            future: event.downloadAndDecryptAttachment(),
            builder: (context, snapshot) => Image.memory(
              snapshot.data?.bytes ?? preview,
              gaplessPlayback: true,
            ),
          ),
        ),
      ),
    );
  }
}
