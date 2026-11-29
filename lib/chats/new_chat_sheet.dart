import 'package:cupertino_ui/cupertino_ui.dart' hide Visibility;
import 'package:matrix/matrix.dart';

import '../state/app_state.dart';
import '../widgets/chunky_button.dart';
import '../widgets/qr.dart';

enum _Mode { direct, join, group, space }

class NewChatSheet extends StatefulWidget {
  const NewChatSheet({super.key, required this.onOpen});

  final void Function(String roomId) onOpen;

  static Future<void> show(
    BuildContext context, {
    required void Function(String roomId) onOpen,
  }) {
    return showCupertinoModalPopup<void>(
      context: context,
      builder: (_) => NewChatSheet(onOpen: onOpen),
    );
  }

  @override
  State<NewChatSheet> createState() => _NewChatSheetState();
}

class _NewChatSheetState extends State<NewChatSheet> {
  _Mode _mode = _Mode.direct;
  final _controller = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String get _placeholder => switch (_mode) {
    _Mode.direct => '@alex:matrix.org',
    _Mode.join => '#room:matrix.org',
    _Mode.group => 'Group name',
    _Mode.space => 'Space name',
  };

  String get _hint => switch (_mode) {
    _Mode.direct => 'Start a private, encrypted chat with one person.',
    _Mode.join => 'Join a public room by its address.',
    _Mode.group => 'Create a private group. Invite people once it’s ready.',
    _Mode.space =>
      'A home for related chats. Add chats to it from their details.',
  };

  String get _action => switch (_mode) {
    _Mode.direct => 'Start chat',
    _Mode.join => 'Join room',
    _Mode.group => 'Create group',
    _Mode.space => 'Create space',
  };

  bool get _valid {
    final text = _controller.text.trim();
    return switch (_mode) {
      _Mode.direct => RegExp(r'^@[^:\s]+:[^\s]+$').hasMatch(text),
      _Mode.join => RegExp(r'^[#!][^:\s]+:[^\s]+$').hasMatch(text),
      _Mode.group => text.isNotEmpty,
      _Mode.space => text.isNotEmpty,
    };
  }

  Future<void> _scan() async {
    final id = await QrScanScreen.scan(context);
    if (id == null || !mounted) return;
    setState(() {
      _mode = id.startsWith('@') ? _Mode.direct : _Mode.join;
      _controller.text = id;
      _error = null;
    });
    await _submit();
  }

  Future<void> _submit() async {
    if (!_valid || _busy) return;
    final client = PrismScope.read(context).client;
    final text = _controller.text.trim();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final roomId = switch (_mode) {
        _Mode.direct => await client.startDirectChat(text),
        _Mode.join => await client.joinRoom(text),
        _Mode.group => await client.createGroupChat(groupName: text),
        _Mode.space => await client.createSpace(
          name: text,
          visibility: Visibility.private,
          waitForSync: true,
        ),
      };
      if (_mode == _Mode.join) {
        await client.waitForRoomInSync(roomId, join: true);
      }
      if (!mounted) return;
      Navigator.of(context).pop();
      if (_mode != _Mode.space) widget.onOpen(roomId);
    } on MatrixException catch (e) {
      setState(() {
        _busy = false;
        _error = e.errorMessage;
      });
    } catch (e) {
      setState(() {
        _busy = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Container(
            decoration: BoxDecoration(
              color: CupertinoColors.systemBackground.resolveFrom(context),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
            ),
            padding: EdgeInsets.fromLTRB(
              20,
              8,
              20,
              20 + MediaQuery.paddingOf(context).bottom,
            ),
            child: SafeArea(
              top: false,
              bottom: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 5,
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: CupertinoColors.systemGrey3.resolveFrom(context),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'New Chat',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: CupertinoColors.label.resolveFrom(context),
                          ),
                        ),
                      ),
                      if (canScanQr)
                        CupertinoButton(
                          padding: const EdgeInsets.only(right: 10),
                          minimumSize: const Size(32, 32),
                          onPressed: _scan,
                          child: Icon(
                            CupertinoIcons.qrcode_viewfinder,
                            size: 26,
                            color: CupertinoTheme.of(context).primaryColor,
                            semanticLabel: 'Scan QR code',
                          ),
                        ),
                      CupertinoButton(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(32, 32),
                        onPressed: () => Navigator.of(context).pop(),
                        child: Icon(
                          CupertinoIcons.xmark_circle_fill,
                          size: 30,
                          color: CupertinoColors.systemGrey3.resolveFrom(
                            context,
                          ),
                          semanticLabel: 'Close',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  CupertinoSlidingSegmentedControl<_Mode>(
                    groupValue: _mode,
                    onValueChanged: (m) => setState(() {
                      _mode = m ?? _Mode.direct;
                      _error = null;
                    }),
                    children: const {
                      _Mode.direct: Text('Person'),
                      _Mode.join: Text('Join room'),
                      _Mode.group: Text('Group'),
                      _Mode.space: Text('Space'),
                    },
                  ),
                  const SizedBox(height: 16),
                  CupertinoTextField(
                    controller: _controller,
                    autofocus: true,
                    autocorrect: false,
                    placeholder: _placeholder,
                    padding: const EdgeInsets.all(14),
                    style: const TextStyle(fontSize: 17),
                    textInputAction: TextInputAction.go,
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _submit(),
                    decoration: BoxDecoration(
                      color: CupertinoColors.tertiarySystemFill.resolveFrom(
                        context,
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _error ?? _hint,
                    style: TextStyle(
                      fontSize: 13,
                      color: _error != null
                          ? CupertinoColors.systemRed
                          : CupertinoColors.secondaryLabel.resolveFrom(context),
                    ),
                  ),
                  const SizedBox(height: 20),
                  ChunkyButton(
                    label: _action,
                    loading: _busy,
                    onPressed: _valid ? _submit : null,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
