import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:matrix/matrix.dart';

import '../utils/format.dart';
import '../widgets/avatar.dart';

class RoomSearchScreen extends StatefulWidget {
  const RoomSearchScreen({super.key, required this.room});

  final Room room;

  @override
  State<RoomSearchScreen> createState() => _RoomSearchScreenState();
}

class _RoomSearchScreenState extends State<RoomSearchScreen> {
  List<Event> _results = const [];
  bool _searching = false;
  String _term = '';
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _run(value));
  }

  Future<void> _run(String value) async {
    final term = value.trim();
    setState(() {
      _term = term;
      _results = const [];
      _searching = term.length >= 2;
    });
    if (term.length < 2) return;
    try {
      final result = await widget.room.searchEvents(
        searchFunc: (e) =>
            !e.redacted &&
            e.type == EventTypes.Message &&
            e.body.toLowerCase().contains(term.toLowerCase()),
        limit: 500,
      );
      if (!mounted || term != _term) return;
      setState(() => _results = result.events);
    } catch (_) {
    } finally {
      if (mounted && term == _term) setState(() => _searching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final secondary = CupertinoColors.secondaryLabel.resolveFrom(context);
    return CupertinoPageScaffold(
      navigationBar: const CupertinoNavigationBar(middle: Text('Search')),
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: CupertinoSearchTextField(
                autofocus: true,
                placeholder: 'Search messages',
                onChanged: _onChanged,
                onSubmitted: _run,
              ),
            ),
            if (_searching) const CupertinoActivityIndicator(),
            Expanded(
              child: _results.isEmpty && !_searching
                  ? Center(
                      child: Text(
                        _term.length < 2
                            ? 'Type at least two letters.'
                            : 'No messages found.',
                        style: TextStyle(color: secondary),
                      ),
                    )
                  : ListView.builder(
                      itemCount: _results.length,
                      itemBuilder: (context, i) {
                        final e = _results[i];
                        final sender = e.senderFromMemoryOrFallback;
                        return CupertinoListTile(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          leadingSize: 32,
                          leading: PrismAvatar(
                            name: sender.calcDisplayname(),
                            mxc: sender.avatarUrl,
                            client: widget.room.client,
                            size: 32,
                          ),
                          title: Text(sender.calcDisplayname()),
                          subtitle: Text(PrismFormat.snippet(e), maxLines: 3),
                          additionalInfo: Text(
                            PrismFormat.listTime(e.originServerTs),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
