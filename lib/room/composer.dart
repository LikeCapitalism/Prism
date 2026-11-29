import 'dart:async';
import 'dart:ui';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:matrix/matrix.dart';

import '../state/app_state.dart';
import '../utils/format.dart';

class Composer extends StatefulWidget {
  const Composer({
    super.key,
    required this.room,
    this.replyTo,
    this.editing,
    this.editingText,
    required this.onDismissContext,
  });

  final Room room;
  final Event? replyTo;
  final Event? editing;
  final String? editingText;
  final VoidCallback onDismissContext;

  @override
  State<Composer> createState() => _ComposerState();
}

class _ComposerState extends State<Composer> {
  final _controller = TextEditingController();
  late final FocusNode _focus = FocusNode(onKeyEvent: _onKey);
  Timer? _typingTimer;
  bool _typing = false;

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
    if (enter && !HardwareKeyboard.instance.isShiftPressed) {
      _send();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _onChanged(String text) {
    setState(() {});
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
      widget.room.sendTextEvent(text, inReplyTo: widget.replyTo);
    }
    widget.onDismissContext();
    _controller.clear();
    _stopTyping();
    setState(() {});
    _focus.requestFocus();
  }

  Future<void> _attach() async {
    final file = await openFile();
    if (file == null) return;
    final bytes = await file.readAsBytes();
    final matrixFile = MatrixFile.fromMimeType(
      bytes: bytes,
      name: file.name,
      mimeType: file.mimeType,
    );
    final room = widget.room;
    if (matrixFile is MatrixImageFile) {
      final image = await MatrixImageFile.create(
        bytes: bytes,
        name: file.name,
        mimeType: matrixFile.mimeType,
        nativeImplementations: room.client.nativeImplementations,
      );
      await room.sendFileEvent(image, shrinkImageMaxDimension: 1600);
    } else {
      await room.sendFileEvent(matrixFile);
    }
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
                    AnimatedSize(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      child: _contextBar(context, accent),
                    ),
                    _inputRow(context, accent, hasText),
                  ],
                ),
        ),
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
          onPressed: _attach,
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
            onPressed: hasText ? _send : null,
            child: Icon(
              CupertinoIcons.arrow_up_circle_fill,
              size: 34,
              color: hasText
                  ? accent
                  : CupertinoColors.systemGrey3.resolveFrom(context),
              semanticLabel: 'Send',
            ),
          ),
        ),
      ],
    );
  }
}
