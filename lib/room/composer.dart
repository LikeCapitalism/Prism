import 'dart:async';
import 'dart:ui';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:matrix/matrix.dart';
import 'package:pasteboard/pasteboard.dart';

import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/avatar.dart';
import '../onboarding/confetti.dart';
import '../widgets/prism_mascot.dart';
import 'attachments.dart';
import 'poll.dart';
import 'voice.dart';

class Composer extends StatefulWidget {
  const Composer({
    super.key,
    required this.room,
    this.replyTo,
    this.editing,
    this.editingText,
    this.threadRootEventId,
    required this.onDismissContext,
  });

  final Room room;
  final Event? replyTo;
  final Event? editing;
  final String? editingText;
  final String? threadRootEventId;
  final VoidCallback onDismissContext;

  @override
  State<Composer> createState() => _ComposerState();
}

class _ComposerState extends State<Composer> {
  final _controller = TextEditingController();
  late final FocusNode _focus = FocusNode(onKeyEvent: _onKey);
  Timer? _typingTimer;
  bool _typing = false;
  List<User> _suggestions = const [];
  bool _recording = false;

  bool get _desktop =>
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.linux;

  @override
  void didUpdateWidget(covariant Composer oldWidget) {
    super.didUpdateWidget(oldWidget);
    final editing = widget.editing;
    if (editing != null && editing.eventId != oldWidget.editing?.eventId) {
      final text = widget.editingText ?? '';
      _controller.text = text;
      _controller.selection = TextSelection.collapsed(offset: text.length);
      _focus.requestFocus();
    } else if (editing == null && oldWidget.editing != null) {
      _controller.clear();
    }
    if (widget.replyTo != null &&
        widget.replyTo?.eventId != oldWidget.replyTo?.eventId) {
      _focus.requestFocus();
    }
  }

  @override
  void dispose() {
    _typingTimer?.cancel();
    if (_typing) widget.room.setTyping(false);
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (!_desktop || event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.escape &&
        (widget.replyTo != null || widget.editing != null)) {
      widget.onDismissContext();
      return KeyEventResult.handled;
    }
    final enter =
        event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter;
    final paste =
        event.logicalKey == LogicalKeyboardKey.keyV &&
        (HardwareKeyboard.instance.isMetaPressed ||
            HardwareKeyboard.instance.isControlPressed);
    if (paste) {
      _pasteImage();
      return KeyEventResult.ignored;
    }
    if (enter && !HardwareKeyboard.instance.isShiftPressed) {
      _send();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  RegExpMatch? _mentionMatch() {
    final selection = _controller.selection;
    final end = selection.isValid
        ? selection.baseOffset
        : _controller.text.length;
    if (end < 0 || end > _controller.text.length) return null;
    return RegExp(r'(?:^|\s)@([^\s@]*)$')
        .firstMatch(_controller.text.substring(0, end));
  }

  void _updateSuggestions() {
    final match = _mentionMatch();
    if (match == null) {
      if (_suggestions.isNotEmpty) setState(() => _suggestions = const []);
      return;
    }
    final query = match.group(1)!.toLowerCase();
    final me = widget.room.client.userID;
    final found = widget.room
        .getParticipants()
        .where(
          (u) =>
              u.id != me &&
              (u.calcDisplayname().toLowerCase().contains(query) ||
                  u.id.toLowerCase().contains(query)),
        )
        .take(5)
        .toList();
    setState(() => _suggestions = found);
  }

  void _insertMention(User user) {
    final text = _controller.text;
    final end = _controller.selection.isValid
        ? _controller.selection.baseOffset
        : text.length;
    final start = text.lastIndexOf('@', end - 1);
    if (start < 0) return;
    final insert = '${user.id} ';
    final next = text.replaceRange(start, end, insert);
    _controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + insert.length),
    );
    setState(() => _suggestions = const []);
    _focus.requestFocus();
  }

  Future<void> _plusMenu() async {
    final choice = await showCupertinoModalPopup<String>(
      context: context,
      builder: (sheet) => CupertinoActionSheet(
        actions: [
          CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(sheet, 'file'),
            child: const Text('Photo or File'),
          ),
          CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(sheet, 'poll'),
            child: const Text('Poll'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(sheet),
          child: const Text('Cancel'),
        ),
      ),
    );
    if (!mounted) return;
    if (choice == 'file') await _attach();
    if (choice == 'poll' && mounted) {
      await PollComposer.show(context, widget.room);
    }
  }

  void _onChanged(String text) {
    setState(() {});
    _updateSuggestions();
    if (text.isEmpty) {
      _stopTyping();
      return;
    }
    if (!_typing) {
      _typing = true;
      widget.room.setTyping(true, timeout: 30000).catchError((_) {});
    }
    _typingTimer?.cancel();
    _typingTimer = Timer(const Duration(seconds: 5), _stopTyping);
  }

  void _stopTyping() {
    _typingTimer?.cancel();
    if (!_typing) return;
    _typing = false;
    widget.room.setTyping(false).catchError((_) {});
  }

  void _send() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    final editing = widget.editing;
    if (editing != null) {
      widget.room.sendTextEvent(text, editEventId: editing.eventId);
    } else {
      widget.room.sendTextEvent(
        text,
        inReplyTo: widget.replyTo,
        threadRootEventId: widget.threadRootEventId,
      );
    }
    widget.onDismissContext();
    _controller.clear();
    if (PrismScope.read(context).takeFirstMessage()) _celebrate();
    _stopTyping();
    setState(() {});
    _focus.requestFocus();
  }

  void _celebrate() {
    final overlay = Overlay.of(context, rootOverlay: true);
    final accent = PrismScope.read(context).accent.color;
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (context) => IgnorePointer(
        child: Stack(
          children: [
            const Positioned.fill(child: ConfettiBurst()),
            Center(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 500),
                curve: Curves.easeOutBack,
                builder: (context, t, child) =>
                    Transform.scale(scale: t, child: child),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PrismMascot(
                      color: accent,
                      size: 120,
                      mood: MascotMood.excited,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'First message sent!',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: CupertinoColors.label.resolveFrom(context),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
    overlay.insert(entry);
    Future<void>.delayed(const Duration(milliseconds: 2600), entry.remove);
  }

  Future<void> _attach() async {
    final file = await openFile();
    if (file == null) return;
    await sendFile(
      widget.room,
      PendingFile(
        bytes: await file.readAsBytes(),
        name: file.name,
        mimeType: file.mimeType,
      ),
      threadRootEventId: widget.threadRootEventId,
    );
  }

  Future<void> _pasteImage() async {
    final bytes = await Pasteboard.image;
    if (bytes == null || !mounted) return;
    await confirmAndSend(context, widget.room, [
      PendingFile(
        bytes: bytes,
        name: 'Pasted image.png',
        mimeType: 'image/png',
      ),
    ], threadRootEventId: widget.threadRootEventId);
  }

  @override
  Widget build(BuildContext context) {
    final accent = PrismScope.of(context).accent.color;
    final hasText = _controller.text.trim().isNotEmpty;
    final canSend = widget.room.canSendDefaultMessages;

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          decoration: BoxDecoration(
            color: CupertinoTheme.of(context).barBackgroundColor
                .withValues(alpha: 0.85),
            border: Border(
              top: BorderSide(
                color: CupertinoColors.separator.resolveFrom(context),
                width: 0.5,
              ),
            ),
          ),
          padding: EdgeInsets.fromLTRB(
            6,
            8,
            8,
            8 + MediaQuery.paddingOf(context).bottom,
          ),
          child: !canSend
              ? Padding(
                  padding: const EdgeInsets.all(10),
                  child: Text(
                    'You can’t send messages in this room.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: CupertinoColors.secondaryLabel.resolveFrom(
                        context,
                      ),
                    ),
                  ),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_suggestions.isNotEmpty) _mentionList(context),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      child: _contextBar(context, accent),
                    ),
                    _recording
                        ? VoiceRecorderBar(
                            room: widget.room,
                            threadRootEventId: widget.threadRootEventId,
                            onClose: () => setState(() => _recording = false),
                          )
                        : _inputRow(context, accent, hasText),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _mentionList(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      decoration: BoxDecoration(
        color: CupertinoColors.systemBackground.resolveFrom(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: CupertinoColors.separator.resolveFrom(context),
          width: 0.5,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final user in _suggestions)
            CupertinoListTile(
              leadingSize: 28,
              leading: PrismAvatar(
                name: user.calcDisplayname(),
                mxc: user.avatarUrl,
                client: widget.room.client,
                size: 28,
              ),
              title: Text(user.calcDisplayname()),
              subtitle: Text(user.id),
              onTap: () => _insertMention(user),
            ),
        ],
      ),
    );
  }

  Widget _contextBar(BuildContext context, Color accent) {
    final editing = widget.editing;
    final reply = widget.replyTo;
    if (editing == null && reply == null) {
      return const SizedBox(width: double.infinity);
    }
    final title = editing != null
        ? 'Editing message'
        : 'Replying to ${reply!.senderFromMemoryOrFallback.calcDisplayname()}';
    final body = editing != null ? null : PrismFormat.snippet(reply!);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 0, 8),
      child: Row(
        children: [
          Icon(
            editing != null
                ? CupertinoIcons.pencil
                : CupertinoIcons.arrowshape_turn_up_left_fill,
            size: 18,
            color: accent,
          ),
          const SizedBox(width: 10),
          Container(
            width: 2.5,
            height: 34,
            decoration: BoxDecoration(
              color: accent,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: CupertinoColors.label.resolveFrom(context),
                  ),
                ),
                if (body != null)
                  Text(
                    body,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: CupertinoColors.secondaryLabel.resolveFrom(
                        context,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          CupertinoButton(
            padding: const EdgeInsets.all(6),
            minimumSize: const Size(32, 32),
            onPressed: widget.onDismissContext,
            child: Icon(
              CupertinoIcons.xmark_circle_fill,
              size: 22,
              color: CupertinoColors.systemGrey2.resolveFrom(context),
              semanticLabel: 'Cancel',
            ),
          ),
        ],
      ),
    );
  }

  Widget _inputRow(BuildContext context, Color accent, bool hasText) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        CupertinoButton(
          padding: const EdgeInsets.all(4),
          minimumSize: const Size(36, 36),
          onPressed: _plusMenu,
          child: Icon(
            CupertinoIcons.plus_circle_fill,
            size: 30,
            color: CupertinoColors.systemGrey.resolveFrom(context),
            semanticLabel: 'Attach',
          ),
        ),
        const SizedBox(width: 2),
        Expanded(
          child: CupertinoTextField(
            controller: _controller,
            focusNode: _focus,
            placeholder: widget.room.encrypted
                ? 'Encrypted message'
                : 'Message',
            minLines: 1,
            maxLines: 6,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            onChanged: _onChanged,
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
            style: const TextStyle(fontSize: 17),
            decoration: BoxDecoration(
              color: CupertinoColors.systemBackground.resolveFrom(context),
              borderRadius: BorderRadius.circular(19),
              border: Border.all(
                color: CupertinoColors.systemGrey4.resolveFrom(context),
                width: 0.8,
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        AnimatedScale(
          scale: hasText ? 1 : 0.85,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutBack,
          child: CupertinoButton(
            padding: const EdgeInsets.all(2),
            minimumSize: const Size(36, 36),
            onPressed: hasText
                ? _send
                : widget.editing == null
                ? () => setState(() => _recording = true)
                : null,
            child: Icon(
              hasText || widget.editing != null
                  ? CupertinoIcons.arrow_up_circle_fill
                  : CupertinoIcons.mic_circle_fill,
              size: 34,
              color: hasText
                  ? accent
                  : CupertinoColors.systemGrey.resolveFrom(context),
              semanticLabel: hasText ? 'Send' : 'Record voice message',
            ),
          ),
        ),
      ],
    );
  }
}
