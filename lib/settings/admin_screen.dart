import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:matrix/matrix.dart';

import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/avatar.dart';
import '../widgets/chunky_button.dart';

class AdminException implements Exception {
  AdminException(this.message);

  final String message;

  @override
  String toString() => message;
}

extension SynapseAdmin on Client {
  Future<Map<String, Object?>> admin(
    RequestType type,
    String path, {
    Object? data,
    Map<String, Object?>? query,
  }) async {
    final base = homeserver;
    if (base == null) throw AdminException('Not connected to a server.');
    final uri = base.resolveUri(
      Uri(
        path: path.startsWith('/') ? path.substring(1) : path,
        queryParameters: query?.map((k, v) => MapEntry(k, '$v')),
      ),
    );
    final request = http.Request(type.name, uri)
      ..headers['Authorization'] = 'Bearer $accessToken';
    if (data != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(data);
    }
    final response = await http.Response.fromStream(
      await httpClient.send(request),
    );
    final body = utf8.decode(response.bodyBytes);
    Object? json;
    try {
      json = body.isEmpty ? <String, Object?>{} : jsonDecode(body);
    } catch (_) {
      json = null;
    }
    if (response.statusCode >= 400 || json is! Map) {
      final message = json is Map && json['error'] is String
          ? json['error'] as String
          : response.statusCode == 404
          ? 'The admin API isn’t reachable. Check the Caddy route for /_synapse/admin.'
          : 'The server answered with status ${response.statusCode}.';
      throw AdminException(message);
    }
    return Map<String, Object?>.from(json);
  }
}

abstract final class ServerAdmin {
  static final _cache = <Client, Future<bool>>{};

  static Future<bool> isAdmin(Client client) {
    final result = _cache.putIfAbsent(client, () async {
      try {
        final response = await client.admin(
          RequestType.GET,
          '/_synapse/admin/v1/users/${Uri.encodeComponent(client.userID!)}/admin',
        );
        return response['admin'] == true;
      } catch (_) {
        return false;
      }
    });
    result.then((admin) {
      if (!admin) _cache.remove(client);
    });
    return result;
  }
}

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  List<Map<String, Object?>>? _tokens;
  List<Map<String, Object?>>? _users;
  bool _busy = false;

  Client get _client => PrismScope.read(context).client;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final tokens = await _client.admin(
        RequestType.GET,
        '/_synapse/admin/v1/registration_tokens',
      );
      final users = await _client.admin(
        RequestType.GET,
        '/_synapse/admin/v2/users',
        query: {'limit': '500', 'guests': 'false'},
      );
      if (!mounted) return;
      setState(() {
        _tokens = [
          for (final t in (tokens['registration_tokens'] as List? ?? []))
            Map<String, Object?>.from(t as Map),
        ];
        _users = [
          for (final u in (users['users'] as List? ?? []))
            Map<String, Object?>.from(u as Map),
        ];
      });
    } catch (e) {
      if (mounted) _alert('Couldn’t load server data', e.toString());
    }
  }

  Future<void> _run(Future<void> Function() task, String failure) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await task();
      await _load();
    } on MatrixException catch (e) {
      _alert(failure, e.errorMessage);
    } catch (e) {
      _alert(failure, e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _alert(String title, String body) {
    if (!mounted) return;
    showCupertinoDialog<void>(
      context: context,
      builder: (dialog) => CupertinoAlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(dialog),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _newToken() async {
    final uses = TextEditingController(text: '5');
    final days = TextEditingController(text: '7');
    final ok = await showCupertinoDialog<bool>(
      context: context,
      builder: (dialog) => CupertinoAlertDialog(
        title: const Text('New Invite Code'),
        content: Column(
          children: [
            const SizedBox(height: 12),
            CupertinoTextField(
              controller: uses,
              keyboardType: TextInputType.number,
              prefix: const Padding(
                padding: EdgeInsets.only(left: 8),
                child: Text('Uses'),
              ),
              placeholder: 'Unlimited',
            ),
            const SizedBox(height: 8),
            CupertinoTextField(
              controller: days,
              keyboardType: TextInputType.number,
              prefix: const Padding(
                padding: EdgeInsets.only(left: 8),
                child: Text('Days'),
              ),
              placeholder: 'Never expires',
            ),
          ],
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    final usesValue = int.tryParse(uses.text.trim());
    final daysValue = int.tryParse(days.text.trim());
    uses.dispose();
    days.dispose();
    if (ok != true) return;
    await _run(() async {
      final created = await _client.admin(
        RequestType.POST,
        '/_synapse/admin/v1/registration_tokens/new',
        data: {
          'uses_allowed': ?usesValue,
          if (daysValue != null)
            'expiry_time': DateTime.now()
                .add(Duration(days: daysValue))
                .millisecondsSinceEpoch,
        },
      );
      final token = created['token'];
      if (token is String) {
        await Clipboard.setData(ClipboardData(text: token));
        _alert('Invite code copied', token);
      }
    }, 'Couldn’t create the code');
  }

  void _tokenActions(Map<String, Object?> token) {
    final code = token['token'] as String;
    showCupertinoModalPopup<void>(
      context: context,
      builder: (sheet) => CupertinoActionSheet(
        title: Text(code),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(sheet);
              Clipboard.setData(ClipboardData(text: code));
            },
            child: const Text('Copy Code'),
          ),
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () {
              Navigator.pop(sheet);
              _run(
                () => _client.admin(
                  RequestType.DELETE,
                  '/_synapse/admin/v1/registration_tokens/${Uri.encodeComponent(code)}',
                ),
                'Couldn’t delete the code',
              );
            },
            child: const Text('Delete Code'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(sheet),
          child: const Text('Cancel'),
        ),
      ),
    );
  }

  void _userActions(Map<String, Object?> user) {
    final id = user['name'] as String;
    final admin = user['admin'] == true || user['admin'] == 1;
    final deactivated = user['deactivated'] == true || user['deactivated'] == 1;
    if (id == _client.userID) return;
    showCupertinoModalPopup<void>(
      context: context,
      builder: (sheet) => CupertinoActionSheet(
        title: Text(id),
        actions: [
          if (!deactivated)
            CupertinoActionSheetAction(
              onPressed: () {
                Navigator.pop(sheet);
                _run(
                  () => _client.admin(
                    RequestType.PUT,
                    '/_synapse/admin/v1/users/${Uri.encodeComponent(id)}/admin',
                    data: {'admin': !admin},
                  ),
                  'Couldn’t change admin rights',
                );
              },
              child: Text(admin ? 'Remove Server Admin' : 'Make Server Admin'),
            ),
          if (!deactivated)
            CupertinoActionSheetAction(
              isDestructiveAction: true,
              onPressed: () {
                Navigator.pop(sheet);
                _confirmDeactivate(id);
              },
              child: const Text('Deactivate Account'),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(sheet),
          child: const Text('Cancel'),
        ),
      ),
    );
  }

  Future<void> _confirmDeactivate(String id) async {
    final ok = await showCupertinoDialog<bool>(
      context: context,
      builder: (dialog) => CupertinoAlertDialog(
        title: const Text('Deactivate Account?'),
        content: Text(
          '$id will be signed out everywhere and can’t sign in again. This can’t be undone.',
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Deactivate'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _run(
      () => _client.admin(
        RequestType.POST,
        '/_synapse/admin/v1/deactivate/${Uri.encodeComponent(id)}',
        data: {'erase': false},
      ),
      'Couldn’t deactivate the account',
    );
  }

  Future<void> _announce() async {
    final controller = TextEditingController();
    final text = await showCupertinoDialog<String>(
      context: context,
      builder: (dialog) => CupertinoAlertDialog(
        title: const Text('Announcement'),
        content: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: CupertinoTextField(
            controller: controller,
            autofocus: true,
            minLines: 2,
            maxLines: 5,
            placeholder: 'Sent to everyone on this server',
          ),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(dialog, controller.text),
            child: const Text('Send'),
          ),
        ],
      ),
    );
    controller.dispose();
    final body = text?.trim() ?? '';
    if (body.isEmpty) return;
    final recipients = (_users ?? const [])
        .where((u) => !(u['deactivated'] == true || u['deactivated'] == 1))
        .map((u) => u['name'] as String)
        .toList();
    await _run(() async {
      for (final id in recipients) {
        await _client.admin(
          RequestType.POST,
          '/_synapse/admin/v1/send_server_notice',
          data: {
            'user_id': id,
            'content': {'msgtype': 'm.text', 'body': body},
          },
        );
      }
      _alert('Announcement sent', 'Delivered to ${recipients.length} people.');
    }, 'Couldn’t send the announcement');
  }

  String _tokenInfo(Map<String, Object?> t) {
    final allowed = t['uses_allowed'];
    final done = (t['completed'] as num?)?.toInt() ?? 0;
    final expiry = (t['expiry_time'] as num?)?.toInt();
    final parts = <String>[
      allowed == null ? '$done used' : '$done of $allowed used',
      if (expiry != null)
        DateTime.fromMillisecondsSinceEpoch(expiry).isBefore(DateTime.now())
            ? 'expired'
            : 'until ${PrismFormat.listTime(DateTime.fromMillisecondsSinceEpoch(expiry))}',
    ];
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final tokens = _tokens;
    final users = _users;
    final secondary = CupertinoColors.secondaryLabel.resolveFrom(context);
    return CupertinoPageScaffold(
      backgroundColor: CupertinoColors.systemGroupedBackground,
      child: CustomScrollView(
        slivers: [
          CupertinoSliverNavigationBar(
            largeTitle: const Text('Server Admin'),
            previousPageTitle: 'Settings',
            trailing: _busy ? const CupertinoActivityIndicator() : null,
          ),
          CupertinoSliverRefreshControl(onRefresh: _load),
          if (tokens == null || users == null)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: CupertinoActivityIndicator()),
            )
          else ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: ChunkyButton(
                        label: 'Invite Code',
                        icon: CupertinoIcons.ticket_fill,
                        onPressed: _busy ? null : _newToken,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ChunkyButton(
                        label: 'Announce',
                        icon: CupertinoIcons.speaker_2_fill,
                        style: ChunkyStyle.outline,
                        onPressed: _busy ? null : _announce,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: CupertinoListSection.insetGrouped(
                header: Text('INVITE CODES (${tokens.length})'),
                children: tokens.isEmpty
                    ? [
                        CupertinoListTile(
                          title: Text(
                            'No invite codes yet.',
                            style: TextStyle(color: secondary),
                          ),
                        ),
                      ]
                    : [
                        for (final t in tokens)
                          CupertinoListTile(
                            title: Text(
                              t['token'] as String,
                              style: const TextStyle(
                                fontFamily: 'Menlo',
                                fontFamilyFallback: [
                                  'SF Mono',
                                  'Consolas',
                                  'monospace',
                                ],
                              ),
                            ),
                            subtitle: Text(_tokenInfo(t)),
                            trailing: const CupertinoListTileChevron(),
                            onTap: () => _tokenActions(t),
                          ),
                      ],
              ),
            ),
            SliverToBoxAdapter(
              child: CupertinoListSection.insetGrouped(
                header: Text('USERS (${users.length})'),
                children: [
                  for (final u in users)
                    CupertinoListTile(
                      leadingSize: 32,
                      leading: PrismAvatar(
                        name:
                            (u['displayname'] as String?) ??
                            (u['name'] as String),
                        client: _client,
                        size: 32,
                      ),
                      title: Text(
                        (u['displayname'] as String?) ?? (u['name'] as String),
                      ),
                      subtitle: Text(u['name'] as String),
                      additionalInfo:
                          (u['deactivated'] == true || u['deactivated'] == 1)
                          ? const Text('Deactivated')
                          : (u['admin'] == true || u['admin'] == 1)
                          ? const Text('Admin')
                          : null,
                      onTap: () => _userActions(u),
                    ),
                ],
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 40)),
          ],
        ],
      ),
    );
  }
}
