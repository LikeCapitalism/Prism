import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:matrix/matrix.dart';

import '../utils/format.dart';

class PinnedBar extends StatelessWidget {
  const PinnedBar({super.key, required this.room});

  final Room room;

  Future<void> _showAll(BuildContext context) {
    final ids = room.pinnedEventIds.reversed.toList();
    return showCupertinoModalPopup<void>(
      context: context,
      builder: (sheet) => CupertinoActionSheet(
        title: Text('Pinned Messages (${ids.length})'),
        actions: [
          for (final id in ids)
            CupertinoActionSheetAction(
              onPressed: () => Navigator.pop(sheet),
              child: _PinnedText(room: room, eventId: id, maxLines: 3),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(sheet),
          child: const Text('Close'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ids = room.pinnedEventIds;
    if (ids.isEmpty) return const SizedBox.shrink();
    final accent = CupertinoTheme.of(context).primaryColor;
    return GestureDetector(
      onTap: () => _showAll(context),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
        decoration: BoxDecoration(
          color: CupertinoTheme.of(context).barBackgroundColor,
          border: Border(
            bottom: BorderSide(
              color: CupertinoColors.separator.resolveFrom(context),
              width: 0.5,
            ),
          ),
        ),
        child: Row(
          children: [
            Icon(CupertinoIcons.pin_fill, size: 16, color: accent),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    ids.length == 1
                        ? 'Pinned message'
                        : '${ids.length} pinned messages',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: accent,
                    ),
                  ),
                  _PinnedText(room: room, eventId: ids.last, maxLines: 1),
                ],
              ),
            ),
            Icon(
              CupertinoIcons.chevron_down,
              size: 14,
              color: CupertinoColors.tertiaryLabel.resolveFrom(context),
            ),
          ],
        ),
      ),
    );
  }
}

class _PinnedText extends StatefulWidget {
  const _PinnedText({
    required this.room,
    required this.eventId,
    required this.maxLines,
  });

  final Room room;
  final String eventId;
  final int maxLines;

  @override
  State<_PinnedText> createState() => _PinnedTextState();
}

class _PinnedTextState extends State<_PinnedText> {
  static final _cache = <String, Future<Event?>>{};
  late Future<Event?> _event = _load();

  Future<Event?> _load() => _cache.putIfAbsent(
    widget.eventId,
    () => widget.room
        .getEventById(widget.eventId)
        .then<Event?>((e) => e)
        .catchError((_) => null),
  );

  @override
  void didUpdateWidget(covariant _PinnedText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.eventId != widget.eventId) _event = _load();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Event?>(
      future: _event,
      builder: (context, snapshot) {
        final event = snapshot.data;
        final text = event == null
            ? (snapshot.connectionState == ConnectionState.done
                  ? 'Message unavailable'
                  : '…')
            : '${event.senderFromMemoryOrFallback.calcDisplayname()}: ${PrismFormat.snippet(event)}';
        return Text(
          text,
          maxLines: widget.maxLines,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 14,
            color: CupertinoColors.label.resolveFrom(context),
          ),
        );
      },
    );
  }
}
