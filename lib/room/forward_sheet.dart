import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:matrix/matrix.dart';

import '../utils/format.dart';
import '../widgets/avatar.dart';

class ForwardSheet extends StatefulWidget {
  const ForwardSheet({super.key, required this.event});

  final Event event;

  static Future<void> show(BuildContext context, Event event) =>
      showCupertinoModalPopup<void>(
        context: context,
        builder: (_) => ForwardSheet(event: event),
      );

  @override
  State<ForwardSheet> createState() => _ForwardSheetState();
}

class _ForwardSheetState extends State<ForwardSheet> {
  String _query = '';
  final Set<String> _sent = {};

  Future<void> _forward(Room target) async {
    final source = widget.event;
    final content = Map<String, Object?>.from(source.content)
      ..remove('m.relates_to')
      ..remove('m.new_content')
      ..remove('m.mentions');
    final type = source.type == EventTypes.Encrypted
        ? EventTypes.Message
        : source.type;
    setState(() => _sent.add(target.id));
    HapticFeedback.lightImpact();
    try {
      await target.sendEvent(content, type: type);
    } catch (_) {
      if (mounted) setState(() => _sent.remove(target.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final client = widget.event.room.client;
    final rooms = client.rooms
        .where(
          (r) =>
              r.membership == Membership.join &&
              !r.isSpace &&
              r.canSendDefaultMessages &&
              r
                  .getLocalizedDisplayname(PrismFormat.i18n)
                  .toLowerCase()
                  .contains(_query),
        )
        .toList();
    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 560,
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: CupertinoColors.systemBackground.resolveFrom(context),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            MediaQuery.paddingOf(context).bottom + 8,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Forward To',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: CupertinoColors.label.resolveFrom(context),
                      ),
                    ),
                  ),
                  CupertinoButton(
                    padding: EdgeInsets.zero,
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Done'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              CupertinoSearchTextField(
                onChanged: (v) =>
                    setState(() => _query = v.trim().toLowerCase()),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView(
                  children: [
                    for (final room in rooms)
                      CupertinoListTile(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        leadingSize: 40,
                        leading: PrismAvatar(
                          name: room.getLocalizedDisplayname(PrismFormat.i18n),
                          mxc: room.avatar,
                          client: client,
                          size: 40,
                        ),
                        title: Text(
                          room.getLocalizedDisplayname(PrismFormat.i18n),
                        ),
                        trailing: _sent.contains(room.id)
                            ? Text(
                                'Sent',
                                style: TextStyle(
                                  color: CupertinoColors.secondaryLabel
                                      .resolveFrom(context),
                                ),
                              )
                            : CupertinoButton(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                minimumSize: const Size(0, 30),
                                color: CupertinoTheme.of(context).primaryColor,
                                borderRadius: BorderRadius.circular(15),
                                onPressed: () => _forward(room),
                                child: Text(
                                  'Send',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: CupertinoTheme.of(context)
                                        .primaryContrastingColor,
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
    );
  }
}
