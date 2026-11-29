import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:matrix/matrix.dart';

import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/avatar.dart';
import 'composer.dart';
import '../widgets/prism_mascot.dart';
import 'attachments.dart';
import 'message_bubble.dart';
import 'room_search.dart';
import 'thread_screen.dart';
import 'pinned_bar.dart';
import 'room_details.dart';

class RoomScreen extends StatefulWidget {
  const RoomScreen({super.key, required this.roomId, this.embedded = false});

  final String roomId;
  final bool embedded;

  @override
  State<RoomScreen> createState() => _RoomScreenState();
}

class _RoomScreenState extends State<RoomScreen> {
  Timeline? _timeline;
  Room? _room;
  final _scroll = ScrollController();
  bool _loadingHistory = false;
  String? _markedRead;
  Event? _replyTo;
  bool _dragging = false;
  CachedPresence? _presence;
  StreamSubscription<CachedPresence>? _presenceSub;
  AppState? _appState;
  Event? _editing;
  StreamSubscription<Object?>? _typingSub;

  static const _bubbleTypes = {
    EventTypes.Message,
    EventTypes.Sticker,
    EventTypes.Encrypted,
    PollEventContent.startType,
  };

  static const _noticeTypes = {
    EventTypes.RoomMember,
    EventTypes.RoomName,
    EventTypes.RoomTopic,
    EventTypes.RoomCreate,
    EventTypes.Encryption,
    EventTypes.RoomAvatar,
  };

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_maybeLoadHistory);
    _open();
  }

  Future<void> _open() async {
    final client = PrismScope.read(context).client;
    final room = client.getRoomById(widget.roomId);
    if (room == null) return;
    _room = room;
    _appState = PrismScope.read(context)..activeRoomId = room.id;
    _appState?.notifications?.clearRoom(room.id);
    final partner = room.directChatMatrixID;
    if (partner != null) {
      room.client
          .fetchCurrentPresence(partner)
          .then((p) {
            if (mounted) setState(() => _presence = p);
          })
          .catchError((_) {});
      _presenceSub = room.client.onPresenceChanged.stream
          .where((p) => p.userid == partner)
          .listen((p) {
            if (mounted) setState(() => _presence = p);
          });
    }
    _typingSub = room.client.onSync.stream
        .where((s) => s.rooms?.join?.containsKey(room.id) ?? false)
        .listen((_) {
          if (mounted) setState(() {});
        });
    final timeline = await room.getTimeline(
      onUpdate: () {
        if (!mounted) return;
        setState(() {});
        _markRead();
      },
    );
    if (!mounted) {
      timeline.cancelSubscriptions();
      return;
    }
    setState(() => _timeline = timeline);
    _markRead();
    if (_visible(timeline).length < 20 && timeline.canRequestHistory) {
      _loadHistory();
    }
  }

  void _markRead() {
    final timeline = _timeline;
    final room = _room;
    if (timeline == null || room == null || timeline.events.isEmpty) return;
    final latest = timeline.events.firstWhere(
      (e) => e.status.isSynced,
      orElse: () => timeline.events.first,
    );
    if (!latest.status.isSynced || latest.eventId == _markedRead) return;
    if (!room.isUnread && room.fullyRead == latest.eventId) return;
    _markedRead = latest.eventId;
    room
        .setReadMarker(latest.eventId, mRead: latest.eventId)
        .catchError((_) {});
  }

  void _maybeLoadHistory() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 600) {
      _loadHistory();
    }
  }

  Future<void> _loadHistory() async {
    final timeline = _timeline;
    if (timeline == null || _loadingHistory || !timeline.canRequestHistory) {
      return;
    }
    setState(() => _loadingHistory = true);
    try {
      await timeline.requestHistory();
    } catch (e) {
      Logs().w('History request failed', e);
    } finally {
      if (mounted) setState(() => _loadingHistory = false);
    }
  }

  void _reply(Event event) => setState(() {
    _editing = null;
    _replyTo = event;
  });

  void _edit(Event event) => setState(() {
    _replyTo = null;
    _editing = event;
  });

  void _clearContext() => setState(() {
    _replyTo = null;
    _editing = null;
  });

  void _toggleReaction(Event event, String key) {
    final timeline = _timeline;
    final room = _room;
    if (timeline == null || room == null) return;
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

  String? _presenceLabel() {
    final presence = _presence;
    if (presence == null) return null;
    if (presence.currentlyActive == true ||
        presence.presence == PresenceType.online) {
      return 'Online';
    }
    final last = presence.lastActiveTimestamp;
    if (last == null) return null;
    return PrismFormat.lastSeen(last);
  }

  void _openDetails() {
    final room = _room;
    if (room == null) return;
    Navigator.of(context).push(
      CupertinoPageRoute<void>(builder: (_) => RoomDetailsScreen(room: room)),
    );
  }

  @override
  void dispose() {
    final state = _appState;
    if (state != null && state.activeRoomId == _room?.id) {
      state.activeRoomId = null;
    }
    _typingSub?.cancel();
    _presenceSub?.cancel();
    _timeline?.cancelSubscriptions();
    _scroll.dispose();
    super.dispose();
  }

  bool _isBubble(Event e) =>
      _bubbleTypes.contains(e.type) &&
      e.relationshipType != RelationshipTypes.edit &&
      e.relationshipType != RelationshipTypes.thread;

  void _openThread(Event root) {
    final room = _room;
    if (room == null) return;
    Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => ThreadScreen(room: room, root: root),
      ),
    );
  }

  bool _isNotice(Event e) {
    if (!_noticeTypes.contains(e.type)) return false;
    if (e.type == EventTypes.RoomMember) {
      final now = e.content.tryGet<String>('membership');
      final before = e.prevContent?.tryGet<String>('membership');
      return now != before;
    }
    return true;
  }

  List<Event> _visible(Timeline timeline) => timeline.events
      .where((e) => _isBubble(e) || _isNotice(e))
      .toList(growable: false);

  bool _groups(Event a, Event b) =>
      _isBubble(a) &&
      _isBubble(b) &&
      a.senderId == b.senderId &&
      a.originServerTs.difference(b.originServerTs).abs() <
          const Duration(minutes: 5);

  bool _needsHeader(Event e, Event? older) {
    if (older == null) return true;
    final gap = e.originServerTs.difference(older.originServerTs);
    return !PrismFormat.sameDay(e.originServerTs, older.originServerTs) ||
        gap > const Duration(minutes: 30);
  }

  @override
  Widget build(BuildContext context) {
    final room = _room;
    if (room == null) {
      return const CupertinoPageScaffold(
        child: Center(child: Text('This chat is no longer available.')),
      );
    }
    final accent = PrismScope.of(context).accent.color;
    final name = room.getLocalizedDisplayname(PrismFormat.i18n);
    final typing = room.typingUsers
        .where((u) => u.id != room.client.userID)
        .toList();
    final subtitle = typing.isNotEmpty
        ? (typing.length == 1
              ? '${typing.first.calcDisplayname()} is typing…'
              : '${typing.length} people are typing…')
        : room.isDirectChat
        ? _presenceLabel() ??
              (room.encrypted ? 'End-to-end encrypted' : 'Direct message')
        : '${room.summary.mJoinedMemberCount ?? room.getParticipants().length} members';

    final timeline = _timeline;
    final events = timeline == null ? const <Event>[] : _visible(timeline);

    return CupertinoPageScaffold(
      navigationBar: CupertinoNavigationBar(
        automaticallyImplyLeading: !widget.embedded,
        previousPageTitle: widget.embedded ? null : 'Chats',
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (room.isDirectChat &&
                room.membership == Membership.join &&
                PrismScope.of(context).calls != null) ...[
              CupertinoButton(
                padding: const EdgeInsets.only(right: 12),
                minimumSize: const Size(28, 28),
                onPressed: () =>
                    PrismScope.read(context).calls!
                        .start(room, CallType.kVoice),
                child: Icon(
                  CupertinoIcons.phone,
                  color: accent,
                  semanticLabel: 'Voice call',
                ),
              ),
              CupertinoButton(
                padding: const EdgeInsets.only(right: 12),
                minimumSize: const Size(28, 28),
                onPressed: () =>
                    PrismScope.read(context).calls!
                        .start(room, CallType.kVideo),
                child: Icon(
                  CupertinoIcons.video_camera,
                  color: accent,
                  semanticLabel: 'Video call',
                ),
              ),
            ],
            CupertinoButton(
              padding: const EdgeInsets.only(right: 12),
              minimumSize: const Size(28, 28),
              onPressed: () => Navigator.of(context).push(
                CupertinoPageRoute<void>(
                  builder: (_) => RoomSearchScreen(room: room),
                ),
              ),
              child: Icon(
                CupertinoIcons.search,
                color: accent,
                semanticLabel: 'Search in chat',
              ),
            ),
            CupertinoButton(
              padding: EdgeInsets.zero,
              minimumSize: const Size(28, 28),
              onPressed: _openDetails,
              child: Icon(
                CupertinoIcons.info_circle,
                color: accent,
                semanticLabel: 'Chat details',
              ),
            ),
          ],
        ),
        middle: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _openDetails,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              PrismAvatar(
                name: name,
                mxc: room.avatar,
                client: room.client,
                size: 30,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      child: Text(
                        subtitle,
                        key: ValueKey(subtitle),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w400,
                          color: typing.isNotEmpty
                              ? accent
                              : CupertinoColors.secondaryLabel.resolveFrom(
                                  context,
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      child: DropTarget(
        enable: room.canSendDefaultMessages,
        onDragEntered: (_) => setState(() => _dragging = true),
        onDragExited: (_) => setState(() => _dragging = false),
        onDragDone: (details) async {
          setState(() => _dragging = false);
          final files = <PendingFile>[
            for (final f in details.files)
              PendingFile(
                bytes: await f.readAsBytes(),
                name: f.name,
                mimeType: f.mimeType,
              ),
          ];
          if (!mounted) return;
          await confirmAndSend(this.context, room, files);
        },
        child: Stack(
          children: [
            _body(context, room, timeline, events),
            if (_dragging)
              Positioned.fill(
                child: IgnorePointer(
                  child: Container(
                    margin: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: accent, width: 2),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      'Drop to send',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _body(
    BuildContext context,
    Room room,
    Timeline? timeline,
    List<Event> events,
  ) {
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          PinnedBar(room: room),
          Expanded(
            child: timeline == null
                ? const Center(child: CupertinoActivityIndicator())
                : CupertinoScrollbar(
                    controller: _scroll,
                    child: ListView.builder(
                      controller: _scroll,
                      reverse: true,
                      padding: const EdgeInsets.only(bottom: 8, top: 8),
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      itemCount: events.length + 1,
                      itemBuilder: (context, i) {
                        if (i == events.length) {
                          return _HistoryFooter(
                            loading: _loadingHistory,
                            canLoad: timeline.canRequestHistory,
                            encrypted: room.encrypted,
                            empty: !events.any(_isBubble),
                          );
                        }
                        final event = events[i];
                        final newer = i > 0 ? events[i - 1] : null;
                        final older = i + 1 < events.length
                            ? events[i + 1]
                            : null;
                        final header = _needsHeader(event, older);
                        final child = _isBubble(event)
                            ? MessageBubble(
                                key: ValueKey(event.eventId),
                                event: event,
                                timeline: timeline,
                                own: event.senderId == room.client.userID,
                                joinsAbove:
                                    !header &&
                                    older != null &&
                                    _groups(event, older),
                                joinsBelow:
                                    newer != null &&
                                    !_needsHeader(newer, event) &&
                                    _groups(newer, event),
                                showSender: true,
                                onReply: _reply,
                                onEdit: _edit,
                                onReact: _toggleReaction,
                                onThread: _openThread,
                              )
                            : _SystemNote(event: event);
                        if (!header) return child;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _TimeHeader(time: event.originServerTs),
                            child,
                          ],
                        );
                      },
                    ),
                  ),
          ),
          if (room.membership == Membership.join)
            Composer(
              room: room,
              replyTo: _replyTo,
              editing: _editing,
              editingText: _editing == null || timeline == null
                  ? null
                  : PrismFormat.snippet(_editing!.getDisplayEvent(timeline)),
              onDismissContext: _clearContext,
            ),
        ],
      ),
    );
  }
}

class _TimeHeader extends StatelessWidget {
  const _TimeHeader({required this.time});

  final DateTime time;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 4),
      child: Text(
        PrismFormat.dayHeader(time),
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: CupertinoColors.secondaryLabel.resolveFrom(context),
        ),
      ),
    );
  }
}

class _SystemNote extends StatelessWidget {
  const _SystemNote({required this.event});

  final Event event;

  @override
  Widget build(BuildContext context) {
    final text = event.type == EventTypes.Encryption
        ? 'Messages in this chat are end-to-end encrypted.'
        : event.calcLocalizedBody(PrismFormat.i18n);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (event.type == EventTypes.Encryption)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Icon(
                CupertinoIcons.lock_fill,
                size: 12,
                color: CupertinoColors.secondaryLabel.resolveFrom(context),
              ),
            ),
          Flexible(
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: CupertinoColors.secondaryLabel.resolveFrom(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryFooter extends StatelessWidget {
  const _HistoryFooter({
    required this.loading,
    required this.canLoad,
    required this.encrypted,
    required this.empty,
  });

  final bool loading;
  final bool canLoad;
  final bool encrypted;
  final bool empty;

  @override
  Widget build(BuildContext context) {
    if (loading || canLoad) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: CupertinoActivityIndicator(),
      );
    }
    final note = Text(
      encrypted
          ? 'This is the beginning of the chat.\nMessages are end-to-end encrypted.'
          : 'This is the beginning of the chat.',
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 13,
        color: CupertinoColors.secondaryLabel.resolveFrom(context),
      ),
    );
    if (empty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(32, 48, 32, 16),
        child: Column(
          children: [
            PrismMascot(
              color: PrismScope.of(context).accent.color,
              size: 100,
              mood: MascotMood.excited,
            ),
            const SizedBox(height: 16),
            Text(
              'Say hi!',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: CupertinoColors.label.resolveFrom(context),
              ),
            ),
            const SizedBox(height: 6),
            note,
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 24, 32, 8),
      child: Text(
        encrypted
            ? 'This is the beginning of the chat.\nMessages are end-to-end encrypted.'
            : 'This is the beginning of the chat.',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 13,
          color: CupertinoColors.secondaryLabel.resolveFrom(context),
        ),
      ),
    );
  }
}
