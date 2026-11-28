import 'package:cupertino_ui/cupertino_ui.dart';

import '../chats/chat_list.dart';
import '../room/room_screen.dart';
import '../settings/settings_screen.dart';
import '../state/app_state.dart';
import '../widgets/prism_mascot.dart';

class HomeShell extends StatelessWidget {
  const HomeShell({super.key});

  static const wideBreakpoint = 840.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth >= wideBreakpoint
          ? const _WideHome()
          : const _CompactHome(),
    );
  }
}

class _CompactHome extends StatelessWidget {
  const _CompactHome();

  @override
  Widget build(BuildContext context) {
    final accent = PrismScope.of(context).accent.color;
    return CupertinoTabScaffold(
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
