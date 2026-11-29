import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:matrix/matrix.dart';

import '../widgets/avatar.dart';

class InviteSheet extends StatefulWidget {
  const InviteSheet({super.key, required this.room, required this.exclude});

  final Room room;
  final Set<String> exclude;

  static Future<void> show(
    BuildContext context, {
    required Room room,
    required Set<String> exclude,
  }) {
    return showCupertinoModalPopup<void>(
      context: context,
      builder: (_) => InviteSheet(room: room, exclude: exclude),
    );
  }

  @override
  State<InviteSheet> createState() => _InviteSheetState();
}

class _InviteSheetState extends State<InviteSheet> {
  final _controller = TextEditingController();
  Timer? _debounce;
  List<Profile> _results = const [];
  bool _searching = false;
  final Set<String> _invited = {};
  final Set<String> _pending = {};
  String? _error;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  String get _term => _controller.text.trim();

  bool get _looksLikeId => RegExp(r'^@[^:\s]+:[^\s]+$').hasMatch(_term);

  void _onChanged(String _) {
    _debounce?.cancel();
    setState(() => _error = null);
    if (_term.length < 2) {
      setState(() => _results = const []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), _search);
  }

  Future<void> _search() async {
    final term = _term;
    setState(() => _searching = true);
    try {
      final response = await widget.room.client.searchUserDirectory(
        term,
        limit: 12,
      );
      if (!mounted || term != _term) return;
      setState(() {
        _results = response.results
            .where((p) => !widget.exclude.contains(p.userId))
            .toList();
      });
    } catch (_) {
      if (mounted) setState(() => _results = const []);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _invite(String userId) async {
    if (_pending.contains(userId) || _invited.contains(userId)) return;
    setState(() {
      _pending.add(userId);
      _error = null;
    });
    try {
      await widget.room.invite(userId);
      HapticFeedback.lightImpact();
      if (mounted) setState(() => _invited.add(userId));
    } on MatrixException catch (e) {
      if (mounted) setState(() => _error = e.errorMessage);
    } catch (e) {
      if (mounted) setState(() => _error = 'Couldn’t invite $userId.');
    } finally {
      if (mounted) setState(() => _pending.remove(userId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final secondary = CupertinoColors.secondaryLabel.resolveFrom(context);
    final rows = <Widget>[
      if (_looksLikeId &&
          !_results.any((p) => p.userId == _term) &&
          !widget.exclude.contains(_term))
        _row(Profile(userId: _term), context),
      for (final profile in _results) _row(profile, context),
    ];

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 560,
            maxHeight: MediaQuery.sizeOf(context).height * 0.8,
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
              8,
              20,
              16 + MediaQuery.paddingOf(context).bottom,
            ),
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
                        'Invite People',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: CupertinoColors.label.resolveFrom(context),
                        ),
                      ),
                    ),
                    CupertinoButton(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(32, 32),
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(
                        'Done',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: CupertinoTheme.of(context).primaryColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                CupertinoSearchTextField(
                  controller: _controller,
                  autofocus: true,
                  placeholder: 'Name or @user:server',
                  autocorrect: false,
                  onChanged: _onChanged,
                ),
                const SizedBox(height: 8),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        color: CupertinoColors.systemRed,
                        fontSize: 13,
                      ),
                    ),
                  ),
                Flexible(
                  child: rows.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 24),
                          child: Center(
                            child: _searching
                                ? const CupertinoActivityIndicator()
                                : Text(
                                    _term.length < 2
                                        ? 'Search by name, or type a full ID like @alex:likecapitalism.de'
                                        : 'No one found. Try their full ID.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: secondary,
                                      fontSize: 14,
                                    ),
                                  ),
                          ),
                        )
                      : ListView(shrinkWrap: true, children: rows),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(Profile profile, BuildContext context) {
    final id = profile.userId;
    final name = profile.displayName ?? id;
    final invited = _invited.contains(id);
    final pending = _pending.contains(id);
    return CupertinoListTile(
      padding: const EdgeInsets.symmetric(vertical: 8),
      leadingSize: 40,
      leading: PrismAvatar(
        name: name,
        mxc: profile.avatarUrl,
        client: widget.room.client,
        size: 40,
      ),
      title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: name == id ? null : Text(id, maxLines: 1),
      trailing: pending
          ? const CupertinoActivityIndicator()
          : invited
          ? Text(
              'Invited',
              style: TextStyle(
                color: CupertinoColors.secondaryLabel.resolveFrom(context),
                fontSize: 15,
              ),
            )
          : CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              minimumSize: const Size(0, 30),
              color: CupertinoTheme.of(context).primaryColor,
              borderRadius: BorderRadius.circular(15),
              onPressed: () => _invite(id),
              child: Text(
                'Invite',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                  color: CupertinoTheme.of(context).primaryContrastingColor,
                ),
              ),
            ),
    );
  }
}
