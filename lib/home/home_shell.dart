import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:matrix/encryption.dart';
import 'package:matrix/matrix.dart';

import '../chats/chat_list.dart';
import '../room/room_screen.dart';
import '../services/push_service.dart';
import '../services/uia_handler.dart';
import '../settings/settings_screen.dart';
import '../settings/verification_screen.dart';
import '../state/app_state.dart';
import '../widgets/prism_mascot.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  static const wideBreakpoint = 840.0;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  StreamSubscription<KeyVerification>? _verifications;
  StreamSubscription<UiaRequest>? _uia;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = PrismScope.read(context);
      state.notifications?.askOnce().then((_) => PushService.registerAll());
      _verifications = state.client.onKeyVerificationRequest.stream.listen((
        request,
      ) {
        if (mounted) VerificationScreen.open(context, request);
      });
      _uia = state.client.onUiaRequest.stream.listen((request) {
        final navigatorContext = state.navigatorKey.currentContext;
        if (navigatorContext == null || !navigatorContext.mounted) return;
        UiaHandler.handle(navigatorContext, state.client, request);
      });
    });
  }

  @override
  void dispose() {
    _verifications?.cancel();
    _uia?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) =>
          constraints.maxWidth >= HomeShell.wideBreakpoint
          ? const _WideHome()
          : const _CompactHome(),
    );
  }
}

class _CompactHome extends StatefulWidget {
  const _CompactHome();

  @override
  State<_CompactHome> createState() => _CompactHomeState();
}

class _CompactHomeState extends State<_CompactHome> {
  final _tabs = CupertinoTabController();
  final _chatsNavigator = GlobalKey<NavigatorState>();
  AppState? _state;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = PrismScope.read(context);
    if (!identical(state, _state)) {
      _state?.roomRequest.removeListener(_onRequest);
      _state = state..roomRequest.addListener(_onRequest);
    }
  }

  @override
  void dispose() {
    _state?.roomRequest.removeListener(_onRequest);
    _tabs.dispose();
    super.dispose();
  }

  void _onRequest() {
    final id = _state?.roomRequest.value;
    if (id == null) return;
    Navigator.of(context, rootNavigator: true).popUntil((r) => r.isFirst);
    _tabs.index = 0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final navigator = _chatsNavigator.currentState;
      if (navigator == null) return;
      navigator.popUntil((r) => r.isFirst);
      navigator.push(
        CupertinoPageRoute<void>(builder: (_) => RoomScreen(roomId: id)),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final accent = PrismScope.of(context).accent.color;
    return CupertinoTabScaffold(
      controller: _tabs,
      tabBar: CupertinoTabBar(
        activeColor: accent,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(CupertinoIcons.chat_bubble_2),
            activeIcon: Icon(CupertinoIcons.chat_bubble_2_fill),
            label: 'Chats',
          ),
          BottomNavigationBarItem(
            icon: Icon(CupertinoIcons.gear),
            activeIcon: Icon(CupertinoIcons.gear_solid),
            label: 'Settings',
          ),
        ],
      ),
      tabBuilder: (context, index) => CupertinoTabView(
        navigatorKey: index == 0 ? _chatsNavigator : null,
        builder: (context) => index == 0
            ? ChatList(
                onOpenRoom: (roomId) => Navigator.of(context).push(
                  CupertinoPageRoute<void>(
                    builder: (_) => RoomScreen(roomId: roomId),
                  ),
                ),
              )
            : const SettingsScreen(),
      ),
    );
  }
}

class _WideHome extends StatefulWidget {
  const _WideHome();

  @override
  State<_WideHome> createState() => _WideHomeState();
}

class _WideHomeState extends State<_WideHome> {
  String? _roomId;
  bool _settings = false;
  AppState? _state;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = PrismScope.read(context);
    if (!identical(state, _state)) {
      _state?.roomRequest.removeListener(_onRequest);
      _state = state..roomRequest.addListener(_onRequest);
    }
  }

  @override
  void dispose() {
    _state?.roomRequest.removeListener(_onRequest);
    super.dispose();
  }

  void _onRequest() {
    final id = _state?.roomRequest.value;
    if (id == null) return;
    Navigator.of(context, rootNavigator: true).popUntil((r) => r.isFirst);
    setState(() {
      _roomId = id;
      _settings = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final separator = CupertinoColors.separator.resolveFrom(context);
    return CupertinoPageScaffold(
      child: Row(
        children: [
          SizedBox(
            width: 360,
            child: ChatList(
              selectedRoomId: _settings ? null : _roomId,
              onOpenRoom: (id) => setState(() {
                _roomId = id;
                _settings = false;
              }),
              onOpenSettings: () => setState(() => _settings = true),
            ),
          ),
          Container(width: 0.5, color: separator),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: _settings
                  ? const SettingsScreen(
                      key: ValueKey('settings'),
                      embedded: true,
                    )
                  : _roomId == null
                  ? const _NoSelection(key: ValueKey('empty'))
                  : RoomScreen(
                      key: ValueKey(_roomId),
                      roomId: _roomId!,
                      embedded: true,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NoSelection extends StatelessWidget {
  const _NoSelection({super.key});

  @override
  Widget build(BuildContext context) {
    final accent = PrismScope.of(context).accent.color;
    return CupertinoPageScaffold(
      backgroundColor: CupertinoColors.secondarySystemBackground,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PrismMascot(color: accent, size: 110, beam: true),
            const SizedBox(height: 20),
            Text(
              'Pick a chat to start talking',
              style: TextStyle(
                fontSize: 17,
                color: CupertinoColors.secondaryLabel.resolveFrom(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
