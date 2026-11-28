import 'dart:async';
import 'dart:ui';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:matrix/matrix.dart';

import '../state/app_state.dart';

class Composer extends StatefulWidget {
  const Composer({super.key, required this.room});

  final Room room;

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
  void dispose() {
    _typingTimer?.cancel();
    if (_typing) widget.room.setTyping(false);
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (!_desktop || event is! KeyDownEvent) return KeyEventResult.ignored;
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
    widget.room.sendTextEvent(text);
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
              : Row(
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
                          color: CupertinoColors.systemBackground.resolveFrom(
                            context,
                          ),
                          borderRadius: BorderRadius.circular(19),
                          border: Border.all(
                            color: CupertinoColors.systemGrey4.resolveFrom(
                              context,
                            ),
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
                              : CupertinoColors.systemGrey3.resolveFrom(
                                  context,
                                ),
                          semanticLabel: 'Send',
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
