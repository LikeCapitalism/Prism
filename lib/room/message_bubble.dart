import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:matrix/matrix.dart';

import '../state/app_state.dart';
import '../theme/palette.dart';
import '../utils/format.dart';
import '../widgets/avatar.dart';
import 'forward_sheet.dart';
import 'link_preview.dart';
import 'poll.dart';
import 'voice.dart';
import 'rich_text.dart';

const quickReactions = ['👍', '❤️', '😂', '😮', '😢', '🎉'];

class MessageBubble extends StatefulWidget {
  const MessageBubble({
    super.key,
    required this.event,
    required this.timeline,
    required this.own,
    required this.joinsAbove,
    required this.joinsBelow,
    required this.showSender,
    required this.onReply,
    required this.onEdit,
    required this.onReact,
    this.onThread,
  });

  final Event event;
  final Timeline timeline;
  final bool own;
  final bool joinsAbove;
  final bool joinsBelow;
  final bool showSender;
  final ValueChanged<Event> onReply;
  final ValueChanged<Event> onEdit;
  final void Function(Event event, String key) onReact;
  final ValueChanged<Event>? onThread;

  @override
  State<MessageBubble> createState() => _MessageBubbleState();
}

class _MessageBubbleState extends State<MessageBubble> {
  double _drag = 0;
  bool _armed = false;

  Event get event => widget.event;
  Timeline get timeline => widget.timeline;
  bool get own => widget.own;

  bool get _canInteract =>
      !event.redacted &&
      event.status.isSent &&
      timeline.room.canSendDefaultMessages;

  bool get _canEdit =>
      own &&
      _canInteract &&
      event.type == EventTypes.Message &&
      {
        MessageTypes.Text,
        MessageTypes.Emote,
        MessageTypes.Notice,
      }.contains(event.messageType);

  bool get _isReply =>
      event.content.tryGetMap<String, Object?>('m.relates_to')?['m.in_reply_to']
          is Map;

  void _onDragUpdate(DragUpdateDetails details) {
    if (!_canInteract) return;
    final next = (_drag + details.delta.dx).clamp(0.0, 72.0);
    final armed = next > 54;
    if (armed && !_armed) HapticFeedback.selectionClick();
    setState(() {
      _drag = next;
      _armed = armed;
    });
  }

  void _onDragEnd(DragEndDetails _) {
    if (_armed) widget.onReply(event);
    setState(() {
      _drag = 0;
      _armed = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final accent = PrismScope.of(context).accent;
    final display = event.getDisplayEvent(timeline);
    final sender = event.senderFromMemoryOrFallback;
    final maxWidth = MediaQuery.sizeOf(context).width.clamp(0, 900) * 0.72;
    final failed = event.status.isError;
    final sending = event.status.isSending;
    final joinsAbove = widget.joinsAbove;
    final joinsBelow = widget.joinsBelow;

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
    final style = PrismScope.of(context).bubbleStyle;
    final textColor = own
        ? (style == BubbleStyle.prism ? const Color(0xFFFFFFFF) : accent.on)
        : CupertinoColors.label.resolveFrom(context);

    final isPoll =
        !display.redacted && display.type == PollEventContent.startType;
    final content = isPoll
        ? PollCard(event: display, timeline: timeline, color: textColor)
        : isMedia
        ? ClipRRect(
            borderRadius: radius,
            child: _ImageContent(event: display),
          )
        : _TextContent(
            event: display,
            color: textColor,
            edited: !identical(display, event),
          );

    final bubble = Container(
      constraints: BoxConstraints(maxWidth: maxWidth.toDouble()),
      padding: isMedia
          ? EdgeInsets.zero
          : const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
      decoration: BoxDecoration(
        color: bubbleColor,
        borderRadius: radius,
        gradient: own && !isMedia ? _ownGradient(context) : null,
      ),
      child: _isReply && !event.redacted
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _ReplyQuote(
                  event: event,
                  timeline: timeline,
                  color: textColor,
                  bar: own ? accent.on.withValues(alpha: 0.5) : accent.color,
                ),
                const SizedBox(height: 6),
                content,
              ],
            )
          : content,
    );

    final showAvatar = !own && widget.showSender;
    final avatarSlot = !own && !timeline.room.isDirectChat;
    final reactions = _Reactions(
      event: event,
      timeline: timeline,
      onToggle: (key) => widget.onReact(event, key),
    );

    return Padding(
      padding: EdgeInsets.only(left: 10, right: 10, top: joinsAbove ? 1.5 : 8),
      child: Column(
        crossAxisAlignment: own
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          if (widget.showSender &&
              !own &&
              !timeline.room.isDirectChat &&
              !joinsAbove)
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
          Stack(
            alignment: Alignment.centerLeft,
            children: [
              if (_drag > 0)
                Positioned(
                  left: own ? 0 : (avatarSlot ? 38 : 0),
                  child: Opacity(
                    opacity: (_drag / 54).clamp(0.0, 1.0),
                    child: Icon(
                      CupertinoIcons.arrowshape_turn_up_left_fill,
                      size: 20,
                      color: _armed
                          ? accent.color
                          : CupertinoColors.systemGrey.resolveFrom(context),
                    ),
                  ),
                ),
              Transform.translate(
                offset: Offset(_drag, 0),
                child: Row(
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
                        onHorizontalDragUpdate: _onDragUpdate,
                        onHorizontalDragEnd: _onDragEnd,
                        onHorizontalDragCancel: () => setState(() {
                          _drag = 0;
                          _armed = false;
                        }),
                        child: Opacity(
                          opacity: sending ? 0.6 : 1,
                          child: bubble,
                        ),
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
              ),
            ],
          ),
          Padding(
            padding: EdgeInsets.only(left: avatarSlot ? 38 : 0),
            child: reactions,
          ),
          if (widget.onThread != null)
            _ThreadChip(
              event: event,
              timeline: timeline,
              onTap: () => widget.onThread!(event),
              leftPad: avatarSlot ? 38 : 0,
            ),
          _ReadBy(event: event, timeline: timeline),
        ],
      ),
    );
  }

  Gradient? _ownGradient(BuildContext context) {
    final state = PrismScope.of(context);
    final accent = state.accent;
    return switch (state.bubbleStyle) {
      BubbleStyle.solid => null,
      BubbleStyle.gradient => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [accent.highlight, accent.color],
      ),
      BubbleStyle.prism => const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFFFF453A),
          Color(0xFFFF9F0A),
          Color(0xFF30D158),
          Color(0xFF0A84FF),
          Color(0xFFBF5AF2),
        ],
      ),
    };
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
        title: _canInteract
            ? Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  for (final key in quickReactions)
                    CupertinoButton(
                      padding: const EdgeInsets.all(4),
                      minimumSize: const Size(40, 40),
                      onPressed: () {
                        Navigator.pop(sheet);
                        widget.onReact(event, key);
                      },
                      child: Text(key, style: const TextStyle(fontSize: 28)),
                    ),
                ],
              )
            : null,
        message: Text(
          '${event.senderFromMemoryOrFallback.calcDisplayname()} · ${PrismFormat.dayHeader(event.originServerTs)}',
        ),
        actions: [
          if (_canInteract)
            CupertinoActionSheetAction(
              onPressed: () {
                Navigator.pop(sheet);
                widget.onReply(event);
              },
              child: const Text('Reply'),
            ),
          if (_canInteract && widget.onThread != null)
            CupertinoActionSheetAction(
              onPressed: () {
                Navigator.pop(sheet);
                widget.onThread!(event);
              },
              child: const Text('Reply in Thread'),
            ),
          if (_canEdit)
            CupertinoActionSheetAction(
              onPressed: () {
                Navigator.pop(sheet);
                widget.onEdit(event);
              },
              child: const Text('Edit'),
            ),
          if (event.status.isSent)
            CupertinoActionSheetAction(
              onPressed: () {
                Navigator.pop(sheet);
                ForwardSheet.show(context, display);
              },
              child: const Text('Forward'),
            ),
          if (event.status.isSent &&
              timeline.room.canChangeStateEvent('m.room.pinned_events'))
            CupertinoActionSheetAction(
              onPressed: () {
                Navigator.pop(sheet);
                final pinned = [...timeline.room.pinnedEventIds];
                if (!pinned.remove(event.eventId)) pinned.add(event.eventId);
                timeline.room.setPinnedEvents(pinned);
              },
              child: Text(
                timeline.room.pinnedEventIds.contains(event.eventId)
                    ? 'Unpin'
                    : 'Pin',
              ),
            ),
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

class _ReplyQuote extends StatefulWidget {
  const _ReplyQuote({
    required this.event,
    required this.timeline,
    required this.color,
    required this.bar,
  });

  final Event event;
  final Timeline timeline;
  final Color color;
  final Color bar;

  @override
  State<_ReplyQuote> createState() => _ReplyQuoteState();
}

class _ReplyQuoteState extends State<_ReplyQuote> {
  late final Future<Event?> _original = widget.event.getReplyEvent(
    widget.timeline,
  );

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Event?>(
      future: _original,
      builder: (context, snapshot) {
        final original = snapshot.data;
        final name =
            original?.senderFromMemoryOrFallback.calcDisplayname() ?? '';
        final text = original == null
            ? (snapshot.connectionState == ConnectionState.done
                  ? 'Original message unavailable'
                  : '…')
            : PrismFormat.snippet(original.getDisplayEvent(widget.timeline));
        return IntrinsicHeight(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 3,
                decoration: BoxDecoration(
                  color: widget.bar,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (name.isNotEmpty)
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: widget.color,
                        ),
                      ),
                    Text(
                      text,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: widget.color.withValues(alpha: 0.75),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Reactions extends StatelessWidget {
  const _Reactions({
    required this.event,
    required this.timeline,
    required this.onToggle,
  });

  final Event event;
  final Timeline timeline;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    final me = timeline.room.client.userID;
    final counts = <String, int>{};
    final mine = <String>{};
    for (final reaction in event.aggregatedEvents(
      timeline,
      RelationshipTypes.reaction,
    )) {
      if (reaction.redacted) continue;
      final key = reaction.content
          .tryGetMap<String, Object?>('m.relates_to')
          ?.tryGet<String>('key');
      if (key == null) continue;
      counts[key] = (counts[key] ?? 0) + 1;
      if (reaction.senderId == me) mine.add(key);
    }
    if (counts.isEmpty) return const SizedBox.shrink();
    final accent = PrismScope.of(context).accent;
    final fill = CupertinoColors.secondarySystemFill.resolveFrom(context);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          for (final entry in counts.entries)
            GestureDetector(
              onTap: () => onToggle(entry.key),
              child: Semantics(
                button: true,
                selected: mine.contains(entry.key),
                label: '${entry.key} ${entry.value}',
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: mine.contains(entry.key) ? accent.soft : fill,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: mine.contains(entry.key)
                          ? accent.color
                          : const Color(0x00000000),
                      width: 1.5,
                    ),
                  ),
                  child: Text(
                    '${entry.key} ${entry.value}',
                    style: TextStyle(
                      fontSize: 13,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: CupertinoColors.label.resolveFrom(context),
                    ),
                  ),
                ),
              ),
            ),
        ],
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
      _requestKeyOnce(event);
      return GestureDetector(
        onTap: () => _requestKeyOnce(event, again: true),
        child: _iconLine(
          CupertinoIcons.lock_fill,
          'Waiting for the keys from your other devices. Tap to ask again.',
          muted,
        ),
      );
    }

    final body = event.calcLocalizedBody(
      PrismFormat.i18n,
      hideReply: true,
      hideEdit: true,
      plaintextBody: true,
    );

    final type = event.messageType;
    if (type == MessageTypes.Audio) {
      return AudioMessage(event: event, color: color);
    }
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

    final formatted =
        event.content.tryGet<String>('format') == 'org.matrix.custom.html'
        ? event.content.tryGet<String>('formatted_body')
        : null;
    final text = RichMessageText(
      plain: body,
      formatted: formatted,
      linkColor: color,
      style: TextStyle(
        fontSize: 17,
        height: 1.28,
        color: type == MessageTypes.Notice ? muted : color,
        fontStyle: type == MessageTypes.Emote ? FontStyle.italic : null,
      ),
      prefix: type == MessageTypes.Emote
          ? TextSpan(
              text: '${event.senderFromMemoryOrFallback.calcDisplayname()} ',
              style: const TextStyle(fontStyle: FontStyle.italic),
            )
          : null,
      suffix: edited
          ? TextSpan(
              text: '  edited',
              style: TextStyle(fontSize: 12, color: muted),
            )
          : null,
    );
    final link = firstLink(body);
    if (link == null) return text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        text,
        LinkPreview(client: event.room.client, url: link, color: color),
      ],
    );
  }

  static final Set<String> _requested = {};

  void _requestKeyOnce(Event event, {bool again = false}) {
    if (!event.canRequestSessionKey) return;
    final session = event.content.tryGet<String>('session_id');
    if (session == null) return;
    if (!_requested.add(session) && !again) return;
    event.requestKey().catchError((_) {});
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

class _ReadBy extends StatelessWidget {
  const _ReadBy({required this.event, required this.timeline});

  final Event event;
  final Timeline timeline;

  @override
  Widget build(BuildContext context) {
    final client = timeline.room.client;
    final readers = event.receipts
        .where((r) => r.user.id != client.userID && r.user.id != event.senderId)
        .toList();
    if (readers.isEmpty) return const SizedBox.shrink();
    final shown = readers.take(5).toList();
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final receipt in shown)
            Padding(
              padding: const EdgeInsets.only(left: 2),
              child: PrismAvatar(
                name: receipt.user.calcDisplayname(),
                mxc: receipt.user.avatarUrl,
                client: client,
                size: 16,
              ),
            ),
          if (readers.length > shown.length)
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Text(
                '+${readers.length - shown.length}',
                style: TextStyle(
                  fontSize: 11,
                  color: CupertinoColors.secondaryLabel.resolveFrom(context),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ThreadChip extends StatelessWidget {
  const _ThreadChip({
    required this.event,
    required this.timeline,
    required this.onTap,
    required this.leftPad,
  });

  final Event event;
  final Timeline timeline;
  final VoidCallback onTap;
  final double leftPad;

  @override
  Widget build(BuildContext context) {
    final replies = event
        .aggregatedEvents(timeline, RelationshipTypes.thread)
        .where((e) => !e.redacted)
        .toList();
    if (replies.isEmpty) return const SizedBox.shrink();
    replies.sort((a, b) => a.originServerTs.compareTo(b.originServerTs));
    final accent = PrismScope.of(context).accent.color;
    final last = replies.last.senderFromMemoryOrFallback.calcDisplayname();
    return Padding(
      padding: EdgeInsets.only(left: leftPad, top: 4),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: CupertinoColors.secondarySystemFill.resolveFrom(context),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(CupertinoIcons.text_bubble_fill, size: 14, color: accent),
              const SizedBox(width: 6),
              Text(
                '${replies.length} ${replies.length == 1 ? 'reply' : 'replies'}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: accent,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                'Last from $last',
                style: TextStyle(
                  fontSize: 12,
                  color: CupertinoColors.secondaryLabel.resolveFrom(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
