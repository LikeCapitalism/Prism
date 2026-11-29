import 'dart:async';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:matrix/matrix.dart';

import '../state/app_state.dart';
import '../theme/palette.dart';
import '../utils/format.dart';
import '../widgets/avatar.dart';
import 'invite_sheet.dart';
import '../settings/verification_screen.dart';

class RoomDetailsScreen extends StatefulWidget {
  const RoomDetailsScreen({super.key, required this.room});

  final Room room;

  @override
  State<RoomDetailsScreen> createState() => _RoomDetailsScreenState();
}

class _RoomDetailsScreenState extends State<RoomDetailsScreen> {
  List<User>? _members;
  StreamSubscription<Object?>? _sync;
  bool _busy = false;

  Room get room => widget.room;
  Client get client => room.client;

  @override
  void initState() {
    super.initState();
    _loadMembers();
    _sync = client.onSync.stream
        .where((s) => s.rooms?.join?.containsKey(room.id) ?? false)
        .listen((_) {
          if (!mounted) return;
          setState(() {});
          _loadMembers();
        });
  }

  @override
  void dispose() {
    _sync?.cancel();
    super.dispose();
  }

  Future<void> _loadMembers() async {
    try {
      final members = await room.requestParticipants();
      members.sort((a, b) {
        final byPower = room
            .getPowerLevelByUserId(b.id)
            .level
            .compareTo(room.getPowerLevelByUserId(a.id).level);
        if (byPower != 0) return byPower;
        return a.calcDisplayname().toLowerCase().compareTo(
          b.calcDisplayname().toLowerCase(),
        );
      });
      if (mounted) setState(() => _members = members);
    } catch (_) {
      if (mounted) setState(() => _members = const []);
    }
  }

  PowerLevel get _myLevel => room.getPowerLevelByUserId(client.userID!);

  String? _roleLabel(String userId) =>
      switch (room.getPowerLevelByUserId(userId).role) {
        PowerLevelRole.owner => 'Owner',
        PowerLevelRole.admin => 'Admin',
        PowerLevelRole.moderator => 'Moderator',
        PowerLevelRole.user => null,
      };

  Future<void> _run(Future<void> Function() task, String failure) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await task();
    } on MatrixException catch (e) {
      _alert(failure, e.errorMessage);
    } catch (e) {
      _alert(failure, e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _alert(String title, String body) {
    if (!mounted) return;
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
  }

  Future<String?> _prompt({
    required String title,
    required String initial,
    required String placeholder,
    bool multiline = false,
  }) async {
    final controller = TextEditingController(text: initial);
    final value = await showCupertinoDialog<String>(
      context: context,
      builder: (dialog) => CupertinoAlertDialog(
        title: Text(title),
        content: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: CupertinoTextField(
            controller: controller,
            autofocus: true,
            placeholder: placeholder,
            minLines: 1,
            maxLines: multiline ? 4 : 1,
          ),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(dialog, controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    return value;
  }

  Future<void> _rename() async {
    final name = await _prompt(
      title: 'Chat Name',
      initial: room.name,
      placeholder: 'Name',
    );
    if (name == null || name.trim().isEmpty) return;
    await _run(() => room.setName(name.trim()), 'Couldn’t rename the chat');
  }

  Future<void> _editTopic() async {
    final topic = await _prompt(
      title: 'Topic',
      initial: room.topic,
      placeholder: 'What’s this chat about?',
      multiline: true,
    );
    if (topic == null) return;
    await _run(
      () => room.setDescription(topic.trim()),
      'Couldn’t change the topic',
    );
  }

  Future<void> _changeAvatar() async {
    final hasCamera = Platform.isIOS || Platform.isAndroid;
    final source = await showCupertinoModalPopup<Object>(
      context: context,
      builder: (sheet) => CupertinoActionSheet(
        title: const Text('Chat Picture'),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(sheet, ImageSource.gallery),
            child: const Text('Choose Photo'),
          ),
          if (hasCamera)
            CupertinoActionSheetAction(
              onPressed: () => Navigator.pop(sheet, ImageSource.camera),
              child: const Text('Take Photo'),
            ),
          if (room.avatar != null)
            CupertinoActionSheetAction(
              isDestructiveAction: true,
              onPressed: () => Navigator.pop(sheet, 'remove'),
              child: const Text('Remove Photo'),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(sheet),
          child: const Text('Cancel'),
        ),
      ),
    );
    if (source == null) return;
    if (source == 'remove') {
      await _run(() => room.setAvatar(null), 'Couldn’t remove the picture');
      return;
    }
    final picked = await ImagePicker().pickImage(
      source: source as ImageSource,
      maxWidth: 1024,
      maxHeight: 1024,
      imageQuality: 88,
      requestFullMetadata: false,
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    await _run(
      () => room.setAvatar(
        MatrixImageFile(
          bytes: bytes,
          name: picked.name,
          mimeType: picked.mimeType,
        ),
      ),
      'Couldn’t update the picture',
    );
  }

  Future<void> _notifications() async {
    final current = room.pushRuleState;
    Widget option(PushRuleState state, String label, BuildContext sheet) =>
        CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(sheet, state),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(label),
              if (state == current) ...[
                const SizedBox(width: 8),
                const Icon(CupertinoIcons.checkmark_alt, size: 18),
              ],
            ],
          ),
        );
    final picked = await showCupertinoModalPopup<PushRuleState>(
      context: context,
      builder: (sheet) => CupertinoActionSheet(
        title: const Text('Notifications'),
        actions: [
          option(PushRuleState.notify, 'All Messages', sheet),
          option(PushRuleState.mentionsOnly, 'Mentions Only', sheet),
          option(PushRuleState.dontNotify, 'Off', sheet),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(sheet),
          child: const Text('Cancel'),
        ),
      ),
    );
    if (picked == null || picked == current) return;
    await _run(
      () => room.setPushRuleState(picked),
      'Couldn’t change notifications',
    );
  }

  String get _notificationLabel => switch (room.pushRuleState) {
    PushRuleState.notify => 'All Messages',
    PushRuleState.mentionsOnly => 'Mentions Only',
    PushRuleState.dontNotify => 'Off',
  };

  void _memberActions(User user) {
    final me = client.userID;
    if (user.id == me) return;
    final theirs = room.getPowerLevelByUserId(user.id);
    final above = _myLevel > theirs;
    final canPromote = room.canChangePowerLevel && above;
    final joined = user.membership == Membership.join;
    final invited = user.membership == Membership.invite;

    showCupertinoModalPopup<void>(
      context: context,
      builder: (sheet) => CupertinoActionSheet(
        title: Text(user.calcDisplayname()),
        message: Text(user.id),
        actions: [
          if (client.encryptionEnabled &&
              client.userDeviceKeys[user.id] != null &&
              joined)
            CupertinoActionSheetAction(
              onPressed: () {
                Navigator.pop(sheet);
                _run(() async {
                  final request = await client.userDeviceKeys[user.id]!
                      .startVerification();
                  if (mounted) await VerificationScreen.open(context, request);
                }, 'Couldn’t start verification');
              },
              child: const Text('Verify'),
            ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(sheet);
              _run(() async {
                final id = await client.startDirectChat(user.id);
                if (!mounted) return;
                PrismScope.read(context).openRoom(id);
              }, 'Couldn’t start a chat');
            },
            child: const Text('Send Message'),
          ),
          if (canPromote && joined && theirs < PowerLevel.moderator)
            CupertinoActionSheetAction(
              onPressed: () {
                Navigator.pop(sheet);
                _run(
                  () =>
                      room.setPower(user.id, PowerLevel.defaultModeratorLevel),
                  'Couldn’t change the role',
                );
              },
              child: const Text('Make Moderator'),
            ),
          if (canPromote &&
              joined &&
              theirs < PowerLevel.admin &&
              _myLevel >= PowerLevel.admin)
            CupertinoActionSheetAction(
              onPressed: () {
                Navigator.pop(sheet);
                _run(
                  () => room.setPower(user.id, PowerLevel.defaultAdminLevel),
                  'Couldn’t change the role',
                );
              },
              child: const Text('Make Admin'),
            ),
          if (canPromote && theirs > PowerLevel.user)
            CupertinoActionSheetAction(
              onPressed: () {
                Navigator.pop(sheet);
                _run(
                  () => room.setPower(user.id, PowerLevel.defaultUserLevel),
                  'Couldn’t change the role',
                );
              },
              child: const Text('Remove Role'),
            ),
          if (room.canKick && above && (joined || invited))
            CupertinoActionSheetAction(
              isDestructiveAction: true,
              onPressed: () {
                Navigator.pop(sheet);
                _run(
                  () => room.kick(user.id),
                  'Couldn’t remove ${user.calcDisplayname()}',
                );
              },
              child: Text(invited ? 'Cancel Invite' : 'Remove from Chat'),
            ),
          if (room.canBan && above)
            CupertinoActionSheetAction(
              isDestructiveAction: true,
              onPressed: () {
                Navigator.pop(sheet);
                _run(
                  () => room.ban(user.id),
                  'Couldn’t ban ${user.calcDisplayname()}',
                );
              },
              child: const Text('Ban'),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(sheet),
          child: const Text('Cancel'),
        ),
      ),
    );
  }

  List<Room> get _addableSpaces => client.rooms
      .where(
        (r) =>
            r.isSpace &&
            r.membership == Membership.join &&
            r.canChangeStateEvent(EventTypes.SpaceChild) &&
            !r.spaceChildren.any((c) => c.roomId == room.id),
      )
      .toList();

  Future<void> _addToSpace() async {
    final space = await showCupertinoModalPopup<Room>(
      context: context,
      builder: (sheet) => CupertinoActionSheet(
        title: const Text('Add to Space'),
        actions: [
          for (final s in _addableSpaces)
            CupertinoActionSheetAction(
              onPressed: () => Navigator.pop(sheet, s),
              child: Text(s.getLocalizedDisplayname(PrismFormat.i18n)),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(sheet),
          child: const Text('Cancel'),
        ),
      ),
    );
    if (space == null) return;
    await _run(
      () => space.setSpaceChild(room.id),
      'Couldn’t add the chat to the space',
    );
  }

  Future<void> _leave() async {
    final confirmed = await showCupertinoModalPopup<bool>(
      context: context,
      builder: (sheet) => CupertinoActionSheet(
        title: Text(
          'Leave “${room.getLocalizedDisplayname(PrismFormat.i18n)}”?',
        ),
        message: const Text(
          'You won’t get new messages. You can only come back if someone invites you.',
        ),
        actions: [
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(sheet, true),
            child: const Text('Leave Chat'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(sheet, false),
          child: const Text('Cancel'),
        ),
      ),
    );
    if (confirmed != true) return;
    await _run(() async {
      await room.leave();
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
    }, 'Couldn’t leave the chat');
  }

  @override
  Widget build(BuildContext context) {
    final accent = PrismScope.of(context).accent;
    final name = room.getLocalizedDisplayname(PrismFormat.i18n);
    final topic = room.topic;
    final members = _members;
    final direct = room.isDirectChat;
    final canName = !direct && room.canChangeStateEvent(EventTypes.RoomName);
    final canTopic = !direct && room.canChangeStateEvent(EventTypes.RoomTopic);
    final canAvatar =
        !direct && room.canChangeStateEvent(EventTypes.RoomAvatar);
    final secondary = CupertinoColors.secondaryLabel.resolveFrom(context);
    final joined =
        members?.where((m) => m.membership == Membership.join).length ?? 0;

    return CupertinoPageScaffold(
      backgroundColor: CupertinoColors.systemGroupedBackground,
      navigationBar: CupertinoNavigationBar(
        middle: const Text('Details'),
        trailing: _busy ? const CupertinoActivityIndicator() : null,
      ),
      child: SafeArea(
        bottom: false,
        child: ListView(
          children: [
            const SizedBox(height: 24),
            Center(
              child: GestureDetector(
                onTap: canAvatar && !_busy ? _changeAvatar : null,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    PrismAvatar(
                      key: ValueKey(room.avatar),
                      name: name,
                      mxc: room.avatar,
                      client: client,
                      size: 96,
                    ),
                    if (canAvatar)
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: accent.color,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: CupertinoColors.systemGroupedBackground
                                  .resolveFrom(context),
                              width: 3,
                            ),
                          ),
                          child: Icon(
                            CupertinoIcons.camera_fill,
                            size: 14,
                            color: accent.on,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                name,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: CupertinoColors.label.resolveFrom(context),
                ),
              ),
            ),
            if (topic.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(32, 6, 32, 0),
                child: Text(
                  topic,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, color: secondary),
                ),
              ),
            if (room.encrypted)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      CupertinoIcons.lock_fill,
                      size: 13,
                      color: PrismColors.success,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'End-to-end encrypted',
                      style: TextStyle(fontSize: 13, color: secondary),
                    ),
                  ],
                ),
              ),
            CupertinoListSection.insetGrouped(
              children: [
                if (canName)
                  CupertinoListTile(
                    title: const Text('Name'),
                    additionalInfo: Text(room.name),
                    trailing: const CupertinoListTileChevron(),
                    onTap: _busy ? null : _rename,
                  ),
                if (canTopic)
                  CupertinoListTile(
                    title: const Text('Topic'),
                    additionalInfo: Text(
                      topic.isEmpty ? 'Add' : topic,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: const CupertinoListTileChevron(),
                    onTap: _busy ? null : _editTopic,
                  ),
                CupertinoListTile(
                  leading: Icon(
                    room.pushRuleState == PushRuleState.notify
                        ? CupertinoIcons.bell_fill
                        : CupertinoIcons.bell_slash_fill,
                    color: CupertinoColors.label.resolveFrom(context),
                  ),
                  title: const Text('Notifications'),
                  additionalInfo: Text(_notificationLabel),
                  trailing: const CupertinoListTileChevron(),
                  onTap: _busy ? null : _notifications,
                ),
              ],
            ),
            if (!room.isSpace && _addableSpaces.isNotEmpty)
              CupertinoListSection.insetGrouped(
                children: [
                  CupertinoListTile(
                    leading: Icon(
                      CupertinoIcons.square_stack_3d_up_fill,
                      color: CupertinoColors.label.resolveFrom(context),
                    ),
                    title: const Text('Add to Space'),
                    trailing: const CupertinoListTileChevron(),
                    onTap: _busy ? null : _addToSpace,
                  ),
                ],
              ),
            CupertinoListSection.insetGrouped(
              header: Text(members == null ? 'MEMBERS' : 'MEMBERS ($joined)'),
              children: [
                if (room.canInvite)
                  CupertinoListTile(
                    leading: Icon(
                      CupertinoIcons.person_add_solid,
                      color: CupertinoTheme.of(context).primaryColor,
                    ),
                    title: Text(
                      'Invite People',
                      style: TextStyle(
                        color: CupertinoTheme.of(context).primaryColor,
                      ),
                    ),
                    onTap: () => InviteSheet.show(
                      context,
                      room: room,
                      exclude: {
                        for (final m in members ?? const <User>[]) m.id,
                      },
                    ).then((_) => _loadMembers()),
                  ),
                if (members == null)
                  const CupertinoListTile(
                    title: Center(child: CupertinoActivityIndicator()),
                  )
                else
                  for (final member in members)
                    CupertinoListTile(
                      leadingSize: 36,
                      leading: PrismAvatar(
                        name: member.calcDisplayname(),
                        mxc: member.avatarUrl,
                        client: client,
                        size: 36,
                      ),
                      title: Text(
                        member.id == client.userID
                            ? '${member.calcDisplayname()} (You)'
                            : member.calcDisplayname(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        member.membership == Membership.invite
                            ? 'Invited'
                            : member.id,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      additionalInfo: _roleLabel(member.id) == null
                          ? null
                          : Text(_roleLabel(member.id)!),
                      onTap: member.id == client.userID
                          ? null
                          : () => _memberActions(member),
                    ),
              ],
            ),
            CupertinoListSection.insetGrouped(
              children: [
                CupertinoListTile(
                  title: const Center(
                    child: Text(
                      'Leave Chat',
                      style: TextStyle(color: CupertinoColors.systemRed),
                    ),
                  ),
                  onTap: _busy ? null : _leave,
                ),
              ],
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }
}
