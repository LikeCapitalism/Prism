import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../state/app_state.dart';
import '../theme/palette.dart';
import '../widgets/chunky_button.dart';
import '../widgets/option_card.dart';
import '../widgets/prism_mascot.dart';
import '../widgets/progress_track.dart';
import '../widgets/speech_bubble.dart';
import 'confetti.dart';
import 'feedback_banner.dart';

enum _Step { welcome, intro, intents, experience, quiz, server, accent, finale }

class OnboardingFlow extends StatefulWidget {
  const OnboardingFlow({super.key});

  @override
  State<OnboardingFlow> createState() => _OnboardingFlowState();
}

class _OnboardingFlowState extends State<OnboardingFlow> {
  static const _quizOptions = [
    'alex@matrix.org',
    '@alex:matrix.org',
    'matrix.org/alex',
  ];
  static const _quizAnswer = 1;

  _Step _step = _Step.welcome;
  bool _forward = true;
  final Set<String> _intents = {};
  String? _experience;
  int? _quizPick;
  bool _quizChecked = false;
  bool _customServer = false;
  final _serverController = TextEditingController();

  @override
  void dispose() {
    _serverController.dispose();
    super.dispose();
  }

  int get _index => _Step.values.indexOf(_step);

  double get _progress {
    const first = 1;
    final last = _Step.values.indexOf(_Step.accent) + 1;
    return ((_index - first) / (last - first)).clamp(0.0, 1.0);
  }

  String get _server {
    if (!_customServer) return 'matrix.org';
    return _serverController.text
        .trim()
        .replaceFirst(RegExp(r'^https?://'), '')
        .replaceAll(RegExp(r'/+$'), '');
  }

  void _go(_Step step) {
    setState(() {
      _forward = step.index > _step.index;
      _step = step;
    });
  }

  void _next() => _go(_Step.values[_index + 1]);

  void _back() {
    if (_index == 0) return;
    if (_step == _Step.quiz) {
      _quizChecked = false;
      _quizPick = null;
    }
    _go(_Step.values[_index - 1]);
  }

  Future<void> _finish({required bool signUp}) async {
    final state = PrismScope.read(context);
    await state.completeOnboarding(
      homeserver: _server.isEmpty ? 'matrix.org' : _server,
      accent: state.accent,
      wantsSignUp: signUp,
      intents: _intents.toList(),
      experience: _experience,
    );
  }

  Future<void> _skipToSignIn() async {
    final state = PrismScope.read(context);
    await state.completeOnboarding(
      homeserver: state.homeserver,
      accent: state.accent,
      wantsSignUp: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = PrismScope.of(context).accent;
    return CupertinoPageScaffold(
      backgroundColor: CupertinoColors.systemBackground,
      child: Stack(
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 360),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) {
              final incoming = child.key == ValueKey(_step);
              final dx = (incoming == _forward) ? 0.18 : -0.18;
              return FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween(
                    begin: Offset(dx, 0),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              );
            },
            child: KeyedSubtree(
              key: ValueKey(_step),
              child: switch (_step) {
                _Step.welcome => _welcome(accent),
                _Step.finale => _finale(accent),
                _ => _lesson(accent),
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _centered(Widget child) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: child,
    ),
  );

  Widget _welcome(PrismAccent accent) {
    return SafeArea(
      child: _centered(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            children: [
              const Spacer(flex: 3),
              PrismMascot(color: accent.color, size: 150, beam: true),
              const SizedBox(height: 28),
              Text(
                'Prism',
                style: TextStyle(
                  fontSize: 44,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1,
                  color: CupertinoColors.label.resolveFrom(context),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Every conversation, in full color.\nPrivate, open and yours.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 19,
                  height: 1.35,
                  color: CupertinoColors.secondaryLabel.resolveFrom(context),
                ),
              ),
              const Spacer(flex: 4),
              ChunkyButton(label: 'Get started', onPressed: _next),
              const SizedBox(height: 12),
              ChunkyButton(
                label: 'I already have an account',
                style: ChunkyStyle.outline,
                onPressed: _skipToSignIn,
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _lesson(PrismAccent accent) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final showBanner = _step == _Step.quiz && _quizChecked;
    return Column(
      children: [
        SafeArea(
          bottom: false,
          child: _centered(
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 20, 4),
              child: Row(
                children: [
                  CupertinoButton(
                    padding: const EdgeInsets.all(8),
                    onPressed: _back,
                    child: Icon(
                      CupertinoIcons.chevron_back,
                      color: CupertinoColors.systemGrey.resolveFrom(context),
                      size: 26,
                      semanticLabel: 'Back',
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(child: ProgressTrack(value: _progress)),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: _centered(
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _coach(accent),
                  const SizedBox(height: 28),
                  ..._body(accent),
                ],
              ),
            ),
          ),
        ),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          transitionBuilder: (child, animation) => SizeTransition(
            sizeFactor: CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
            ),
            alignment: Alignment.topCenter,
            child: child,
          ),
          child: showBanner
              ? FeedbackBanner(
                  key: const ValueKey('banner'),
                  correct: _quizPick == _quizAnswer,
                  detail: _quizPick == _quizAnswer
                      ? 'That’s a Matrix ID. You’ll get one just like it.'
                      : 'The answer is ${_quizOptions[_quizAnswer]}',
                  onContinue: _next,
                )
              : Container(
                  key: const ValueKey('action'),
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(
                        color: PrismColors.cardBorder.resolveFrom(context),
                        width: 2,
                      ),
                    ),
                  ),
                  padding: EdgeInsets.fromLTRB(
                    20,
                    16,
                    20,
                    16 +
                        (bottomInset > 0
                            ? 0
                            : MediaQuery.paddingOf(context).bottom),
                  ),
                  child: _centered(_primaryAction()),
                ),
        ),
      ],
    );
  }

  Widget _coach(PrismAccent accent) {
    final (String line, MascotMood mood) = switch (_step) {
      _Step.intro => (
        "Hi, I'm Pip! I'll get you chatting on Prism in under a minute.",
        MascotMood.happy,
      ),
      _Step.intents => ('What brings you to Prism?', MascotMood.curious),
      _Step.experience => ('How well do you know Matrix?', MascotMood.curious),
      _Step.quiz when _quizChecked && _quizPick == _quizAnswer => (
        'You got it! You are a natural.',
        MascotMood.excited,
      ),
      _Step.quiz when _quizChecked => (
        "Close! Don't worry, everyone mixes these up.",
        MascotMood.sad,
      ),
      _Step.quiz => (
        'Quick one: which of these is a Matrix ID?',
        MascotMood.curious,
      ),
      _Step.server => ('Where should your account live?', MascotMood.happy),
      _Step.accent => ("Pick a color. I'll wear it too!", MascotMood.excited),
      _ => ('', MascotMood.happy),
    };

    if (_step == _Step.intro) {
      return Column(
        children: [
          const SizedBox(height: 24),
          PrismMascot(color: accent.color, size: 160, mood: mood),
          const SizedBox(height: 28),
          SpeechBubble(text: line),
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        PrismMascot(color: accent.color, size: 84, mood: mood),
        const SizedBox(width: 8),
        Expanded(child: SpeechBubble(text: line)),
      ],
    );
  }

  List<Widget> _body(PrismAccent accent) {
    return switch (_step) {
      _Step.intro => [_introFacts()],
      _Step.intents => _intentOptions(),
      _Step.experience => _experienceOptions(accent),
      _Step.quiz => _quiz(),
      _Step.server => _serverOptions(accent),
      _Step.accent => [_accentGrid(accent)],
      _ => const [],
    };
  }

  Widget _introFacts() {
    Widget fact(IconData icon, Color color, String title, String body) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              OptionGlyph(icon: icon, color: color),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: CupertinoColors.label.resolveFrom(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      body,
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.3,
                        color: CupertinoColors.secondaryLabel.resolveFrom(
                          context,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
    return Column(
      children: [
        fact(
          CupertinoIcons.globe,
          const Color(0xFF30B0C7),
          'Open network',
          'Talk to anyone on Matrix, whatever app they use.',
        ),
        fact(
          CupertinoIcons.lock_fill,
          const Color(0xFF34C759),
          'Encrypted',
          'Private chats are end-to-end encrypted by default.',
        ),
        fact(
          CupertinoIcons.person_2_fill,
          const Color(0xFFFF9500),
          'Yours to keep',
          'Pick the server you trust, or run your own.',
        ),
      ],
    );
  }

  List<Widget> _intentOptions() {
    const options = [
      (
        'friends',
        'Friends and family',
        CupertinoIcons.heart_fill,
        Color(0xFFFF2D55),
      ),
      ('communities', 'Communities', CupertinoIcons.globe, Color(0xFF30B0C7)),
      (
        'work',
        'Work and teams',
        CupertinoIcons.briefcase_fill,
        Color(0xFF007AFF),
      ),
      (
        'privacy',
        'Privacy',
        CupertinoIcons.lock_shield_fill,
        Color(0xFF34C759),
      ),
      ('curious', 'Just curious', CupertinoIcons.sparkles, Color(0xFFFF9500)),
    ];
    return [
      _caption('Pick as many as you like.'),
      for (final (id, title, icon, color) in options)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: OptionCard(
            title: title,
            leading: OptionGlyph(icon: icon, color: color),
            selected: _intents.contains(id),
            trailing: _intents.contains(id)
                ? Icon(
                    CupertinoIcons.checkmark_circle_fill,
                    color: PrismScope.of(context).accent.color,
                  )
                : null,
            onTap: () => setState(() {
              if (!_intents.remove(id)) _intents.add(id);
            }),
          ),
        ),
    ];
  }

  List<Widget> _experienceOptions(PrismAccent accent) {
    const options = [
      ('new', "I'm brand new", 'Never heard of it', 1),
      ('heard', "I've heard of it", 'I know the basics', 2),
      ('user', 'I use it already', 'I have used Element or similar', 3),
      ('admin', 'I run my own server', 'Homeservers are my thing', 4),
    ];
    return [
      for (final (id, title, subtitle, bars) in options)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: OptionCard(
            title: title,
            subtitle: subtitle,
            leading: _SignalBars(
              level: bars,
              color: _experience == id
                  ? accent.color
                  : CupertinoColors.systemGrey.resolveFrom(context),
            ),
            selected: _experience == id,
            onTap: () => setState(() {
              _experience = id;
              if (id == 'admin' && !_customServer) _customServer = true;
            }),
          ),
        ),
    ];
  }

  List<Widget> _quiz() {
    return [
      for (var i = 0; i < _quizOptions.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: OptionCard(
            title: _quizOptions[i],
            mono: true,
            centered: true,
            tone: _quizTone(i),
            dimmed: _quizChecked && i != _quizAnswer && i != _quizPick,
            trailing: _quizChecked && (i == _quizAnswer || i == _quizPick)
                ? _ResultMark(correct: i == _quizAnswer)
                : null,
            onTap: _quizChecked ? null : () => setState(() => _quizPick = i),
          ),
        ),
      AnimatedSize(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
        child: _quizChecked
            ? const Padding(
                padding: EdgeInsets.only(top: 12),
                child: _IdAnatomy(),
              )
            : const SizedBox(width: double.infinity),
      ),
    ];
  }

  OptionTone _quizTone(int i) {
    if (!_quizChecked) {
      return _quizPick == i ? OptionTone.selected : OptionTone.neutral;
    }
    if (i == _quizAnswer) return OptionTone.correct;
    if (i == _quizPick) return OptionTone.wrong;
    return OptionTone.neutral;
  }

  List<Widget> _serverOptions(PrismAccent accent) {
    return [
      OptionCard(
        title: 'matrix.org',
        subtitle: 'Free, public and the most popular',
        leading: OptionGlyph(
          icon: CupertinoIcons.cloud_fill,
          color: accent.color,
        ),
        trailing: _Pill(label: 'Recommended', color: accent.color),
        selected: !_customServer,
        onTap: () => setState(() => _customServer = false),
      ),
      const SizedBox(height: 12),
      OptionCard(
        title: 'Another server',
        subtitle: "Your company's, a friend's or your own",
        leading: const OptionGlyph(
          icon: CupertinoIcons.building_2_fill,
          color: Color(0xFFAF52DE),
        ),
        selected: _customServer,
        onTap: () => setState(() => _customServer = true),
      ),
      AnimatedSize(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        child: _customServer
            ? Padding(
                padding: const EdgeInsets.only(top: 16),
                child: CupertinoTextField(
                  controller: _serverController,
                  autofocus: true,
                  placeholder: 'example.org',
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  textInputAction: TextInputAction.done,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) {
                    if (_server.isNotEmpty) _next();
                  },
                  prefix: Padding(
                    padding: const EdgeInsets.only(left: 14),
                    child: Text(
                      'https://',
                      style: TextStyle(
                        color: CupertinoColors.secondaryLabel.resolveFrom(
                          context,
                        ),
                        fontSize: 17,
                      ),
                    ),
                  ),
                  padding: const EdgeInsets.fromLTRB(4, 16, 14, 16),
                  style: const TextStyle(fontSize: 17),
                  decoration: BoxDecoration(
                    color: CupertinoColors.secondarySystemBackground
                        .resolveFrom(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: PrismColors.cardBorder.resolveFrom(context),
                      width: 2,
                    ),
                  ),
                ),
              )
            : const SizedBox(width: double.infinity),
      ),
    ];
  }

  Widget _accentGrid(PrismAccent current) {
    final state = PrismScope.of(context);
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 18,
      runSpacing: 18,
      children: [
        for (final accent in state.accents)
          Semantics(
            button: true,
            selected: accent == current,
            label: accent.name,
            child: GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                state.setAccent(accent);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutBack,
                width: 64,
                height: 64,
                padding: EdgeInsets.all(accent == current ? 5 : 0),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: accent == current
                        ? accent.color
                        : const Color(0x00000000),
                    width: 3,
                  ),
                ),
                child: Container(
                  decoration: BoxDecoration(
                    color: accent.color,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(color: accent.lip, offset: const Offset(0, 3)),
                    ],
                  ),
                  child: accent == current
                      ? Icon(CupertinoIcons.checkmark_alt, color: accent.on)
                      : null,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _caption(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 15,
        color: CupertinoColors.secondaryLabel.resolveFrom(context),
      ),
    ),
  );

  Widget _primaryAction() {
    return switch (_step) {
      _Step.intents => ChunkyButton(
        label: 'Continue',
        onPressed: _intents.isEmpty ? null : _next,
      ),
      _Step.experience => ChunkyButton(
        label: 'Continue',
        onPressed: _experience == null ? null : _next,
      ),
      _Step.quiz => ChunkyButton(
        label: 'Check',
        onPressed: _quizPick == null
            ? null
            : () {
                final correct = _quizPick == _quizAnswer;
                if (correct) {
                  HapticFeedback.mediumImpact();
                } else {
                  HapticFeedback.heavyImpact();
                }
                setState(() => _quizChecked = true);
              },
      ),
      _Step.server => ChunkyButton(
        label: 'Continue',
        onPressed: _customServer && _server.isEmpty ? null : _next,
      ),
      _Step.accent => ChunkyButton(label: 'Looks great', onPressed: _next),
      _ => ChunkyButton(label: 'Continue', onPressed: _next),
    };
  }

  Widget _finale(PrismAccent accent) {
    final correct = _quizPick == _quizAnswer;
    return Stack(
      children: [
        SafeArea(
          child: _centered(
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                children: [
                  const Spacer(flex: 2),
                  PrismMascot(
                    color: accent.color,
                    size: 140,
                    mood: MascotMood.excited,
                    beam: true,
                  ),
                  const SizedBox(height: 24),
                  Text(
                    "You're all set!",
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                      color: accent.color,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Now let’s get you into your account.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 17,
                      color: CupertinoColors.secondaryLabel.resolveFrom(
                        context,
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  Row(
                    children: [
                      Expanded(
                        child: _StatTile(
                          label: 'Server',
                          value: _server.isEmpty ? 'matrix.org' : _server,
                          icon: CupertinoIcons.cloud_fill,
                          color: const Color(0xFF007AFF),
                          delay: 0,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _StatTile(
                          label: 'Quiz',
                          value: correct ? '1 / 1' : '0 / 1',
                          icon: CupertinoIcons.star_fill,
                          color: const Color(0xFFFF9500),
                          delay: 120,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _StatTile(
                          label: 'Color',
                          value: accent.name,
                          icon: CupertinoIcons.paintbrush_fill,
                          color: accent.color,
                          delay: 240,
                        ),
                      ),
                    ],
                  ),
                  const Spacer(flex: 3),
                  ChunkyButton(
                    label: 'Create my account',
                    onPressed: () => _finish(signUp: true),
                  ),
                  const SizedBox(height: 12),
                  ChunkyButton(
                    label: 'I already have an account',
                    style: ChunkyStyle.outline,
                    onPressed: () => _finish(signUp: false),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        ),
        const Positioned.fill(child: ConfettiBurst()),
      ],
    );
  }
}

class _SignalBars extends StatelessWidget {
  const _SignalBars({required this.level, required this.color});

  final int level;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final off = CupertinoColors.systemGrey4.resolveFrom(context);
    return SizedBox(
      width: 44,
      height: 44,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 1; i <= 4; i++)
            Container(
              width: 6,
              height: 8.0 + i * 6,
              margin: const EdgeInsets.symmetric(horizontal: 1.5, vertical: 6),
              decoration: BoxDecoration(
                color: i <= level ? color : off,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
        ],
      ),
    );
  }
}

class _ResultMark extends StatelessWidget {
  const _ResultMark({required this.correct});

  final bool correct;

  @override
  Widget build(BuildContext context) {
    final color = correct ? PrismColors.success : PrismColors.danger;
    return Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: Icon(
        correct ? CupertinoIcons.checkmark_alt : CupertinoIcons.xmark,
        size: 15,
        color: const Color(0xFFFFFFFF),
      ),
    );
  }
}

class _IdAnatomy extends StatelessWidget {
  const _IdAnatomy();

  @override
  Widget build(BuildContext context) {
    final secondary = CupertinoColors.secondaryLabel.resolveFrom(context);
    final label = CupertinoColors.label.resolveFrom(context);
    final faint = CupertinoColors.tertiaryLabel.resolveFrom(context);
    const mono = ['SF Mono', 'Consolas', 'DejaVu Sans Mono', 'monospace'];

    Widget part(String text, String caption, {bool muted = false}) =>
        IntrinsicWidth(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                text,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Menlo',
                  fontFamilyFallback: mono,
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: muted ? faint : label,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                height: 2,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(
                  color: caption.isEmpty
                      ? const Color(0x00000000)
                      : PrismColors.cardBorder.resolveFrom(context),
                  borderRadius: BorderRadius.circular(1),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                caption,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.6,
                  color: secondary,
                ),
              ),
            ],
          ),
        );

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 12 * (1 - t)),
          child: child,
        ),
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
        decoration: BoxDecoration(
          color: CupertinoColors.secondarySystemBackground.resolveFrom(context),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            part('@alex', 'NAME'),
            part(':', '', muted: true),
            part('matrix.org', 'SERVER'),
          ],
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.delay,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final int delay;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 520 + delay),
      curve: Interval(delay / (520 + delay), 1, curve: Curves.easeOutBack),
      builder: (context, t, child) => Opacity(
        opacity: t.clamp(0.0, 1.0),
        child: Transform.scale(scale: 0.6 + 0.4 * t, child: child),
      ),
      child: Container(
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color, width: 2),
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                label.toUpperCase(),
                style: TextStyle(
                  color: onColor(color),
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
              decoration: BoxDecoration(
                color: PrismColors.card.resolveFrom(context),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                children: [
                  Icon(icon, color: color, size: 20),
                  const SizedBox(height: 6),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: color,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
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
