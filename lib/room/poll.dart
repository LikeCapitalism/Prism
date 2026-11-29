import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:matrix/matrix.dart';

import '../state/app_state.dart';
import '../theme/palette.dart';
import '../widgets/chunky_button.dart';

class PollCard extends StatelessWidget {
  const PollCard({
    super.key,
    required this.event,
    required this.timeline,
    required this.color,
  });

  final Event event;
  final Timeline timeline;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final PollEventContent poll;
    try {
      poll = event.parsedPollEventContent;
    } catch (_) {
      return Text('Poll', style: TextStyle(color: color));
    }
    final start = poll.pollStartContent;
    final responses = event.getPollResponses(timeline);
    final ended = event.getPollHasBeenEnded(timeline);
    final me = timeline.room.client.userID;
    final mine = responses[me] ?? const <String>{};
    final counts = <String, int>{};
    for (final answers in responses.values) {
      for (final id in answers) {
        counts[id] = (counts[id] ?? 0) + 1;
      }
    }
    final total = responses.length;
    final showResults =
        ended || mine.isNotEmpty || start.kind == PollKind.disclosed;
    final canVote = !ended && timeline.room.canSendDefaultMessages;

    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 240),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(CupertinoIcons.chart_bar_alt_fill, size: 16, color: color),
              const SizedBox(width: 6),
              Text(
                ended ? 'Poll ended' : 'Poll',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: color.withValues(alpha: 0.7),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            start.question.mText,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          const SizedBox(height: 10),
          for (final answer in start.answers)
            _AnswerRow(
              text: answer.mText,
              selected: mine.contains(answer.id),
              fraction: total == 0 ? 0 : (counts[answer.id] ?? 0) / total,
              count: counts[answer.id] ?? 0,
              showResults: showResults,
              color: color,
              onTap: canVote
                  ? () {
                      HapticFeedback.selectionClick();
                      final next = mine.contains(answer.id)
                          ? (mine.toSet()..remove(answer.id))
                          : start.maxSelections <= 1
                          ? {answer.id}
                          : ({...mine, answer.id}.take(start.maxSelections))
                                .toSet();
                      event.answerPoll(next.toList());
                    }
                  : null,
            ),
          const SizedBox(height: 4),
          Row(
            children: [
              Text(
                '$total ${total == 1 ? 'vote' : 'votes'}',
                style: TextStyle(
                  fontSize: 12,
                  color: color.withValues(alpha: 0.7),
                ),
              ),
              const Spacer(),
              if (!ended && event.senderId == me)
                GestureDetector(
                  onTap: () => event.endPoll(),
                  child: Text(
                    'End poll',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AnswerRow extends StatelessWidget {
  const _AnswerRow({
    required this.text,
    required this.selected,
    required this.fraction,
    required this.count,
    required this.showResults,
    required this.color,
    required this.onTap,
  });

  final String text;
  final bool selected;
  final double fraction;
  final int count;
  final bool showResults;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: color.withValues(alpha: selected ? 0.9 : 0.25),
            width: selected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            if (showResults)
              Positioned.fill(
                child: FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: fraction.clamp(0.0, 1.0),
                  child: ColoredBox(color: color.withValues(alpha: 0.14)),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              child: Row(
                children: [
                  Icon(
                    selected
                        ? CupertinoIcons.checkmark_circle_fill
                        : CupertinoIcons.circle,
                    size: 18,
                    color: color,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      text,
                      style: TextStyle(fontSize: 15, color: color),
                    ),
                  ),
                  if (showResults)
                    Text(
                      '$count',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: color.withValues(alpha: 0.8),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PollComposer extends StatefulWidget {
  const PollComposer({super.key, required this.room});

  final Room room;

  static Future<void> show(BuildContext context, Room room) =>
      showCupertinoModalPopup<void>(
        context: context,
        builder: (_) => PollComposer(room: room),
      );

  @override
  State<PollComposer> createState() => _PollComposerState();
}

class _PollComposerState extends State<PollComposer> {
  final _question = TextEditingController();
  final _answers = [TextEditingController(), TextEditingController()];
  bool _anonymous = false;
  bool _busy = false;

  @override
  void dispose() {
    _question.dispose();
    for (final c in _answers) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _valid =>
      _question.text.trim().isNotEmpty &&
      _answers.where((c) => c.text.trim().isNotEmpty).length >= 2;

  Future<void> _send() async {
    if (!_valid || _busy) return;
    setState(() => _busy = true);
    final answers = [
      for (final (i, c) in _answers.indexed)
        if (c.text.trim().isNotEmpty)
          PollAnswer(id: 'answer-$i', mText: c.text.trim()),
    ];
    try {
      await widget.room.startPoll(
        question: _question.text.trim(),
        answers: answers,
        kind: _anonymous ? PollKind.undisclosed : PollKind.disclosed,
      );
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(TextEditingController c, String placeholder) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: CupertinoTextField(
      controller: c,
      placeholder: placeholder,
      padding: const EdgeInsets.all(12),
      onChanged: (_) => setState(() {}),
      decoration: BoxDecoration(
        color: CupertinoColors.tertiarySystemFill.resolveFrom(context),
        borderRadius: BorderRadius.circular(10),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final accent = PrismScope.of(context).accent;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 560,
            maxHeight: MediaQuery.sizeOf(context).height * 0.85,
          ),
          child: Container(
            decoration: BoxDecoration(
              color: CupertinoColors.systemBackground.resolveFrom(context),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
            ),
            padding: EdgeInsets.fromLTRB(
              20,
              16,
              20,
              16 + MediaQuery.paddingOf(context).bottom,
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'New Poll',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: CupertinoColors.label.resolveFrom(context),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _field(_question, 'Ask a question'),
                  const SizedBox(height: 6),
                  for (final (i, c) in _answers.indexed)
                    _field(c, 'Option ${i + 1}'),
                  if (_answers.length < 10)
                    CupertinoButton(
                      padding: EdgeInsets.zero,
                      onPressed: () =>
                          setState(() => _answers.add(TextEditingController())),
                      child: Row(
                        children: [
                          Icon(CupertinoIcons.add_circled, color: accent.color),
                          const SizedBox(width: 6),
                          Text(
                            'Add option',
                            style: TextStyle(color: accent.color),
                          ),
                        ],
                      ),
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Hide results until people vote',
                          style: TextStyle(
                            color: CupertinoColors.label.resolveFrom(context),
                          ),
                        ),
                      ),
                      CupertinoSwitch(
                        value: _anonymous,
                        activeTrackColor: PrismColors.success,
                        onChanged: (v) => setState(() => _anonymous = v),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  ChunkyButton(
                    label: 'Create Poll',
                    loading: _busy,
                    onPressed: _valid ? _send : null,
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
