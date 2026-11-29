import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:matrix/matrix.dart';

import '../utils/format.dart';
import 'composer.dart';
import 'message_bubble.dart';

class ThreadScreen extends StatefulWidget {
  const ThreadScreen({super.key, required this.room, required this.root});

  final Room room;
  final Event root;

  @override
  State<ThreadScreen> createState() => _ThreadScreenState();
}

class _ThreadScreenState extends State<ThreadScreen> {
  Timeline? _timeline;
  final Map<String, Event> _fetched = {};
  Event? _replyTo;
  Event? _editing;

  Room get room => widget.room;

  @override
  void initState() {
    super.initState();
    room
        .getTimeline(
          onUpdate: () {
            if (mounted) setState(() {});
          },
        )
        .then((t) {
          if (mounted) setState(() => _timeline = t);
        });
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    try {
      final response = await room.client.getRelatingEventsWithRelType(
        room.id,
        widget.root.eventId,
        RelationshipTypes.thread,
        limit: 200,
      );
      final encryption = room.client.encryption;
      for (final raw in response.chunk) {
        var event = Event.fromMatrixEvent(raw, room);
        if (event.type == EventTypes.Encrypted && encryption != null) {
          try {
            event = await encryption.decryptRoomEvent(event);
          } catch (_) {}
        }
        _fetched[event.eventId] = event;
      }
      if (mounted) setState(() {});
    } catch (_) {}
  }

  @override
  void dispose() {
    _timeline?.cancelSubscriptions();
    super.dispose();
  }

  bool _inThread(Event e) =>
      e.relationshipType == RelationshipTypes.thread &&
      e.relationshipEventId == widget.root.eventId;

  List<Event> _events(Timeline timeline) {
    final byId = <String, Event>{..._fetched};
    for (final e in timeline.events.where(_inThread)) {
      byId[e.eventId] = e;
    }
    final replies =
        byId.values
            .where(
              (e) =>
                  e.type == EventTypes.Message ||
                  e.type == EventTypes.Encrypted ||
                  e.type == EventTypes.Sticker,
            )
            .toList()
          ..sort((a, b) => b.originServerTs.compareTo(a.originServerTs));
    final root =
        timeline.events
            .where((e) => e.eventId == widget.root.eventId)
            .firstOrNull ??
        widget.root;
    return [...replies, root];
  }

  void _toggleReaction(Event event, String key) {
    final timeline = _timeline;
    if (timeline == null) return;
    final mine = event
        .aggregatedEvents(timeline, RelationshipTypes.reaction)
        .where(
          (r) =>
              !r.redacted &&
              r.senderId == room.client.userID &&
              r.content
                      .tryGetMap<String, Object?>('m.relates_to')
                      ?.tryGet<String>('key') ==
                  key,
        )
        .firstOrNull;
    if (mine != null) {
      mine.redactEvent().catchError((_) => null);
    } else {
      room.sendReaction(event.eventId, key).catchError((_) => null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final timeline = _timeline;
    final events = timeline == null ? const <Event>[] : _events(timeline);
    return CupertinoPageScaffold(
      navigationBar: CupertinoNavigationBar(
        middle: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Thread'),
            Text(
              room.getLocalizedDisplayname(PrismFormat.i18n),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w400,
                color: CupertinoColors.secondaryLabel.resolveFrom(context),
              ),
            ),
          ],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: timeline == null
                  ? const Center(child: CupertinoActivityIndicator())
                  : ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: events.length,
                      itemBuilder: (context, i) {
                        final event = events[i];
                        final isRoot = i == events.length - 1;
                        final bubble = MessageBubble(
                          key: ValueKey(event.eventId),
                          event: event,
                          timeline: timeline,
                          own: event.senderId == room.client.userID,
                          joinsAbove: false,
                          joinsBelow: false,
                          showSender: true,
                          onReply: (e) => setState(() {
                            _editing = null;
                            _replyTo = e;
                          }),
                          onEdit: (e) => setState(() {
                            _replyTo = null;
                            _editing = e;
                          }),
                          onReact: _toggleReaction,
                        );
                        if (!isRoot) return bubble;
                        return Column(
                          children: [
                            bubble,
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: Text(
                                events.length == 1
                                    ? 'No replies yet'
                                    : '${events.length - 1} ${events.length == 2 ? 'reply' : 'replies'}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: CupertinoColors.secondaryLabel
                                      .resolveFrom(context),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
            ),
            if (room.membership == Membership.join)
              Composer(
                room: room,
                threadRootEventId: widget.root.eventId,
                replyTo: _replyTo,
                editing: _editing,
                editingText: _editing == null || timeline == null
                    ? null
                    : PrismFormat.snippet(_editing!.getDisplayEvent(timeline)),
                onDismissContext: () => setState(() {
                  _replyTo = null;
                  _editing = null;
                }),
              ),
          ],
        ),
      ),
    );
  }
}
