import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:matrix/matrix.dart';

import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/avatar.dart';
import '../widgets/chunky_button.dart';
import '../widgets/prism_mascot.dart';
import '../widgets/qr.dart';
import 'new_chat_sheet.dart';

class ChatList extends StatefulWidget {
  const ChatList({
    super.key,
    required this.onOpenRoom,
    this.selectedRoomId,
    this.onOpenSettings,
  });

  final void Function(String roomId) onOpenRoom;
  final String? selectedRoomId;
  final VoidCallback? onOpenSettings;

  @override
  State<ChatList> createState() => _ChatListState();
}

class _ChatListState extends State<ChatList> {
  final _search = TextEditingController();
  String _query = '';
  Timer? _messageDebounce;
  List<Event> _messageHits = const [];
  bool _searchingMessages = false;
  String? _spaceId;
  bool _showArchived = false;

  Widget _chatSliver(List<Room> list) => SliverList.builder(
    itemCount: list.length,
    itemBuilder: (context, i) {
      final room = list[i];
      return _ChatRow(
        room: room,
        selected: room.id == widget.selectedRoomId,
        showDivider: i < list.length - 1,
        onTap: () => widget.onOpenRoom(room.id),
        onLongPress: () => _actions(room),
      );
    },
  );

  Future<void> _spaceActions(Room space) async {
    await showCupertinoModalPopup<void>(
      context: context,
      builder: (sheet) => CupertinoActionSheet(
        title: Text(space.getLocalizedDisplayname(PrismFormat.i18n)),
        actions: [
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () {
              Navigator.pop(sheet);
              if (_spaceId == space.id) setState(() => _spaceId = null);
              space.leave();
            },
            child: const Text('Leave Space'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(sheet),
          child: const Text('Cancel'),
        ),
      ),
    );
  }

  Widget _spaceBar(List<Room> spaces) {
    final accent = PrismScope.of(context).accent;
    Widget chip({
      required String label,
      required bool selected,
      required VoidCallback onTap,
      Room? space,
    }) => GestureDetector(
      onTap: onTap,
      onLongPress: space == null ? null : () => _spaceActions(space),
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: EdgeInsets.fromLTRB(space == null ? 14 : 4, 4, 14, 4),
        decoration: BoxDecoration(
          color: selected
              ? accent.color
              : CupertinoColors.secondarySystemFill.resolveFrom(context),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (space != null) ...[
              PrismAvatar(
                name: label,
                mxc: space.avatar,
                client: space.client,
                size: 24,
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: selected
                    ? accent.on
                    : CupertinoColors.label.resolveFrom(context),
              ),
            ),
          ],
        ),
      ),
    );
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          chip(
            label: 'All',
            selected: _spaceId == null,
            onTap: () => setState(() => _spaceId = null),
          ),
          for (final space in spaces)
            chip(
              label: space.getLocalizedDisplayname(PrismFormat.i18n),
              selected: _spaceId == space.id,
              onTap: () => setState(
                () => _spaceId = _spaceId == space.id ? null : space.id,
              ),
              space: space,
            ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _messageDebounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onQuery(String value) {
    setState(() => _query = value.trim().toLowerCase());
    _messageDebounce?.cancel();
    if (_query.length < 3) {
      setState(() => _messageHits = const []);
      return;
    }
    _messageDebounce = Timer(
      const Duration(milliseconds: 450),
      () => _searchMessages(_query),
    );
  }

  Future<void> _searchMessages(String term) async {
    final client = PrismScope.read(context).client;
    setState(() => _searchingMessages = true);
    try {
      final response = await client.search(
        Categories(roomEvents: RoomEventsCriteria(searchTerm: term)),
      );
      if (!mounted || term != _query) return;
      final hits = <Event>[];
      for (final result
          in response.searchCategories.roomEvents?.results ?? const []) {
        final raw = result.result;
        if (raw == null) continue;
        final room = client.getRoomById(raw.roomId ?? '');
        if (room == null) continue;
        hits.add(Event.fromMatrixEvent(raw, room));
      }
      setState(() => _messageHits = hits.take(20).toList());
    } catch (_) {
      if (mounted) setState(() => _messageHits = const []);
    } finally {
      if (mounted) setState(() => _searchingMessages = false);
    }
  }

  void _newChat() => NewChatSheet.show(context, onOpen: widget.onOpenRoom);

  Future<void> _actions(Room room) async {
    final invite = room.membership == Membership.invite;
    await showCupertinoModalPopup<void>(
      context: context,
      builder: (sheetContext) => CupertinoActionSheet(
        title: Text(room.getLocalizedDisplayname(PrismFormat.i18n)),
        actions: [
          if (!invite)
            CupertinoActionSheetAction(
              onPressed: () {
                Navigator.pop(sheetContext);
                room.setFavourite(!room.isFavourite);
              },
              child: Text(
                room.isFavourite
                    ? 'Remove from Favourites'
                    : 'Add to Favourites',
              ),
            ),
          if (!invite)
            CupertinoActionSheetAction(
              onPressed: () {
                Navigator.pop(sheetContext);
                room.setLowPriority(!room.isLowPriority);
              },
              child: Text(room.isLowPriority ? 'Unarchive' : 'Archive'),
            ),
          if (!invite)
            CupertinoActionSheetAction(
              onPressed: () {
                Navigator.pop(sheetContext);
                final wasUnread = room.isUnread;
                room.markUnread(!wasUnread);
                final last = room.lastEvent;
                if (wasUnread && last != null) {
                  room.setReadMarker(last.eventId, mRead: last.eventId);
                }
              },
              child: Text(room.isUnread ? 'Mark as Read' : 'Mark as Unread'),
            ),
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () {
              Navigator.pop(sheetContext);
              room.leave();
            },
            child: Text(invite ? 'Decline Invite' : 'Leave Chat'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(sheetContext),
          child: const Text('Cancel'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = PrismScope.of(context);
    final client = state.client;
    final accent = state.accent.color;

    return CupertinoPageScaffold(
      child: StreamBuilder<Object?>(
        stream: client.onSync.stream,
        builder: (context, _) {
          final spaces = client.rooms
              .where((r) => r.isSpace && r.membership == Membership.join)
              .toList();
          final space = _spaceId == null ? null : client.getRoomById(_spaceId!);
          final inSpace = space == null
              ? null
              : {
                  for (final c in space.spaceChildren)
                    if (c.roomId != null) c.roomId!,
                };
          final rooms = client.rooms
              .where((r) => r.membership != Membership.leave)
              .where((r) => !r.isSpace || r.membership == Membership.invite)
              .where((r) => inSpace == null || inSpace.contains(r.id))
              .where(
                (r) =>
                    _query.isEmpty ||
                    r
                        .getLocalizedDisplayname(PrismFormat.i18n)
                        .toLowerCase()
                        .contains(_query),
              )
              .toList();
          final invites = rooms
              .where((r) => r.membership == Membership.invite)
              .toList();
          final joined = rooms
              .where((r) => r.membership != Membership.invite)
              .toList();
          final favourites = joined.where((r) => r.isFavourite).toList();
          final archived = joined
              .where((r) => !r.isFavourite && r.isLowPriority)
              .toList();
          final regular = joined
              .where((r) => !r.isFavourite && !r.isLowPriority)
              .toList();
          final syncing = client.prevBatch == null;

          return CustomScrollView(
            slivers: [
              CupertinoSliverNavigationBar(
                largeTitle: const Text('Chats'),
                leading: widget.onOpenSettings == null
                    ? null
                    : CupertinoButton(
                        padding: EdgeInsets.zero,
                        onPressed: widget.onOpenSettings,
                        child: Icon(
                          CupertinoIcons.gear,
                          color: accent,
                          semanticLabel: 'Settings',
                        ),
                      ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (canScanQr)
                      CupertinoButton(
                        padding: const EdgeInsets.only(right: 14),
                        minimumSize: const Size(28, 28),
                        onPressed: () => scanAndOpen(
                          context,
                          client: client,
                          onOpen: widget.onOpenRoom,
                        ),
                        child: Icon(
                          CupertinoIcons.qrcode_viewfinder,
                          color: accent,
                          semanticLabel: 'Scan QR code',
                        ),
                      ),
                    CupertinoButton(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(28, 28),
                      onPressed: _newChat,
                      child: Icon(
                        CupertinoIcons.square_pencil,
                        color: accent,
                        semanticLabel: 'New chat',
                      ),
                    ),
                  ],
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: CupertinoSearchTextField(
                    controller: _search,
                    onChanged: _onQuery,
                  ),
                ),
              ),
              if (spaces.isNotEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: _spaceBar(spaces),
                  ),
                ),
              if (syncing && client.rooms.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: _Connecting()),
                )
              else if (rooms.isEmpty &&
                  _messageHits.isEmpty &&
                  !_searchingMessages)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _EmptyChats(
                    searching: _query.isNotEmpty,
                    onNewChat: _newChat,
                  ),
                )
              else ...[
                if (invites.isNotEmpty) ...[
                  const _SectionHeader('Invites'),
                  SliverList.builder(
                    itemCount: invites.length,
                    itemBuilder: (context, i) => _InviteRow(
                      room: invites[i],
                      onAccept: () async {
                        await invites[i].join();
                        widget.onOpenRoom(invites[i].id);
                      },
                    ),
                  ),
                ],
                if (favourites.isNotEmpty) ...[
                  const _SectionHeader('Favourites'),
                  _chatSliver(favourites),
                ],
                if (regular.isNotEmpty) ...[
                  if (invites.isNotEmpty || favourites.isNotEmpty)
                    const _SectionHeader('Chats'),
                  _chatSliver(regular),
                ],
                if (archived.isNotEmpty) ...[
                  SliverToBoxAdapter(
                    child: CupertinoButton(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
                      onPressed: () =>
                          setState(() => _showArchived = !_showArchived),
                      child: Row(
                        children: [
                          Icon(
                            CupertinoIcons.archivebox,
                            size: 18,
                            color: CupertinoColors.secondaryLabel.resolveFrom(
                              context,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Archived (${archived.length})',
                            style: TextStyle(
                              fontSize: 15,
                              color: CupertinoColors.secondaryLabel.resolveFrom(
                                context,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Icon(
                            _showArchived
                                ? CupertinoIcons.chevron_up
                                : CupertinoIcons.chevron_down,
                            size: 14,
                            color: CupertinoColors.tertiaryLabel.resolveFrom(
                              context,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_showArchived) _chatSliver(archived),
                ],
                if (_query.length >= 3 &&
                    (_messageHits.isNotEmpty || _searchingMessages)) ...[
                  const _SectionHeader('Messages'),
                  if (_searchingMessages && _messageHits.isEmpty)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.all(12),
                        child: CupertinoActivityIndicator(),
                      ),
                    ),
                  SliverList.builder(
                    itemCount: _messageHits.length,
                    itemBuilder: (context, i) {
                      final hit = _messageHits[i];
                      final sender = hit.senderFromMemoryOrFallback;
                      return CupertinoListTile(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        leadingSize: 36,
                        leading: PrismAvatar(
                          name: sender.calcDisplayname(),
                          mxc: sender.avatarUrl,
                          client: hit.room.client,
                          size: 36,
                        ),
                        title: Text(
                          hit.room.getLocalizedDisplayname(PrismFormat.i18n),
                        ),
                        subtitle: Text(
                          '${sender.calcDisplayname()}: ${PrismFormat.snippet(hit)}',
                          maxLines: 2,
                        ),
                        additionalInfo: Text(
                          PrismFormat.listTime(hit.originServerTs),
                        ),
                        onTap: () => widget.onOpenRoom(hit.room.id),
                      );
                    },
                  ),
                ],
                const SliverToBoxAdapter(child: SizedBox(height: 32)),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
        child: Text(
          title.toUpperCase(),
          style: TextStyle(
            fontSize: 13,
            letterSpacing: 0.3,
            color: CupertinoColors.secondaryLabel.resolveFrom(context),
          ),
        ),
      ),
    );
  }
}

class _ChatRow extends StatefulWidget {
  const _ChatRow({
    required this.room,
    required this.selected,
    required this.showDivider,
    required this.onTap,
    required this.onLongPress,
  });

  final Room room;
  final bool selected;
  final bool showDivider;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  State<_ChatRow> createState() => _ChatRowState();
}

class _ChatRowState extends State<_ChatRow> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final room = widget.room;
    final accent = PrismScope.of(context).accent;
    final name = room.getLocalizedDisplayname(PrismFormat.i18n);
    final unread = room.isUnread;
    final count = room.notificationCount;
    final last = room.lastEvent;
    final time = last?.originServerTs ?? room.latestEventReceivedTime;

    final background = widget.selected
        ? accent.soft
        : _pressed
        ? CupertinoColors.systemFill.resolveFrom(context)
        : const Color(0x00000000);

    return Semantics(
      button: true,
      label: '$name${unread ? ', unread' : ''}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) => setState(() => _pressed = false),
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        onSecondaryTap: widget.onLongPress,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Row(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    PrismAvatar(
                      name: name,
                      mxc: room.avatar,
                      client: room.client,
                      size: 52,
                    ),
                    if (room.encrypted)
                      Positioned(
                        right: -2,
                        bottom: -2,
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: CupertinoColors.systemBackground.resolveFrom(
                              context,
                            ),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            CupertinoIcons.lock_fill,
                            size: 11,
                            color: CupertinoColors.systemGrey.resolveFrom(
                              context,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(0, 11, 12, 11),
                    decoration: BoxDecoration(
                      border: widget.showDivider && !widget.selected
                          ? Border(
                              bottom: BorderSide(
                                color: CupertinoColors.separator.resolveFrom(
                                  context,
                                ),
                                width: 0.5,
                              ),
                            )
                          : null,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: unread
                                      ? FontWeight.w700
                                      : FontWeight.w600,
                                  color: CupertinoColors.label.resolveFrom(
                                    context,
                                  ),
                                ),
                              ),
                            ),
                            if (room.pushRuleState != PushRuleState.notify)
                              Padding(
                                padding: const EdgeInsets.only(left: 6),
                                child: Icon(
                                  CupertinoIcons.bell_slash_fill,
                                  size: 14,
                                  color: CupertinoColors.tertiaryLabel
                                      .resolveFrom(context),
                                  semanticLabel: 'Muted',
                                ),
                              ),
                            const SizedBox(width: 8),
                            Text(
                              PrismFormat.listTime(time),
                              style: TextStyle(
                                fontSize: 15,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                                color: unread
                                    ? accent.color
                                    : CupertinoColors.secondaryLabel
                                          .resolveFrom(context),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                PrismFormat.preview(room),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15,
                                  height: 1.25,
                                  color: CupertinoColors.secondaryLabel
                                      .resolveFrom(context),
                                ),
                              ),
                            ),
                            if (unread) ...[
                              const SizedBox(width: 8),
                              Container(
                                constraints: const BoxConstraints(minWidth: 20),
                                height: 20,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: accent.color,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  count > 0
                                      ? (count > 99 ? '99+' : '$count')
                                      : '',
                                  style: TextStyle(
                                    color: accent.on,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InviteRow extends StatefulWidget {
  const _InviteRow({required this.room, required this.onAccept});

  final Room room;
  final Future<void> Function() onAccept;

  @override
  State<_InviteRow> createState() => _InviteRowState();
}

class _InviteRowState extends State<_InviteRow> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final room = widget.room;
    final name = room.getLocalizedDisplayname(PrismFormat.i18n);
    final prism = PrismScope.of(context).accent;
    final accent = prism.color;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          PrismAvatar(
            name: name,
            mxc: room.avatar,
            client: room.client,
            size: 44,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: CupertinoColors.label.resolveFrom(context),
              ),
            ),
          ),
          if (_busy)
            const CupertinoActivityIndicator()
          else ...[
            CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              onPressed: () => room.leave(),
              child: Text(
                'Decline',
                style: TextStyle(
                  color: CupertinoColors.secondaryLabel.resolveFrom(context),
                ),
              ),
            ),
            CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              color: accent,
              borderRadius: BorderRadius.circular(16),
              minimumSize: const Size(0, 32),
              onPressed: () async {
                setState(() => _busy = true);
                try {
                  await widget.onAccept();
                } finally {
                  if (mounted) setState(() => _busy = false);
                }
              },
              child: Text(
                'Join',
                style: TextStyle(color: prism.on, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Connecting extends StatelessWidget {
  const _Connecting();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const CupertinoActivityIndicator(radius: 14),
        const SizedBox(height: 12),
        Text(
          'Fetching your chats…',
          style: TextStyle(
            color: CupertinoColors.secondaryLabel.resolveFrom(context),
          ),
        ),
      ],
    );
  }
}

class _EmptyChats extends StatelessWidget {
  const _EmptyChats({required this.searching, required this.onNewChat});

  final bool searching;
  final VoidCallback onNewChat;

  @override
  Widget build(BuildContext context) {
    final accent = PrismScope.of(context).accent;
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          PrismMascot(
            color: accent.color,
            size: 96,
            mood: searching ? MascotMood.curious : MascotMood.happy,
          ),
          const SizedBox(height: 20),
          Text(
            searching ? 'No matches' : 'No chats yet',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: CupertinoColors.label.resolveFrom(context),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            searching
                ? 'Try a different name.'
                : 'Say hi to someone or join a room to get going.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              color: CupertinoColors.secondaryLabel.resolveFrom(context),
            ),
          ),
          if (!searching) ...[
            const SizedBox(height: 24),
            SizedBox(
              width: 240,
              child: ChunkyButton(label: 'Start a chat', onPressed: onNewChat),
            ),
          ],
        ],
      ),
    );
  }
}
