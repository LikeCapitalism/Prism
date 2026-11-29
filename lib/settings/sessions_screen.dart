import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:url_launcher/url_launcher.dart';

import '../state/app_state.dart';
import '../theme/palette.dart';
import '../utils/format.dart';
import 'verification_screen.dart';

class SessionsScreen extends StatefulWidget {
  const SessionsScreen({super.key});

  @override
  State<SessionsScreen> createState() => _SessionsScreenState();
}

class _SessionsScreenState extends State<SessionsScreen> {
  List<Device>? _devices;
  String? _error;
  bool _busy = false;

  Client get _client => PrismScope.read(context).client;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final devices = await _client.getDevices() ?? [];
      devices.sort((a, b) => (b.lastSeenTs ?? 0).compareTo(a.lastSeenTs ?? 0));
      if (!mounted) return;
      setState(() {
        _devices = devices;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'Couldn’t load your sessions.');
    }
  }

  Device? get _current {
    final id = _client.deviceID;
    return _devices?.where((d) => d.deviceId == id).firstOrNull;
  }

  List<Device> get _others =>
      _devices?.where((d) => d.deviceId != _client.deviceID).toList() ??
      const [];

  String _name(Device device) {
    final name = device.displayName?.trim();
    return name == null || name.isEmpty ? device.deviceId : name;
  }

  IconData _icon(Device device) {
    final name = _name(device).toLowerCase();
    if (name.contains('iphone') ||
        name.contains('ios') ||
        name.contains('android') ||
        name.contains('mobile')) {
      return CupertinoIcons.device_phone_portrait;
    }
    if (name.contains('ipad') || name.contains('tablet')) {
      return CupertinoIcons.device_phone_landscape;
    }
    if (name.contains('web') ||
        name.contains('chrome') ||
        name.contains('firefox') ||
        name.contains('safari') ||
        name.contains('browser')) {
      return CupertinoIcons.globe;
    }
    if (name.contains('mac')) return CupertinoIcons.device_laptop;
    return CupertinoIcons.device_desktop;
  }

  bool? _verified(Device device) {
    final keys =
        _client.userDeviceKeys[_client.userID]?.deviceKeys[device.deviceId];
    if (keys == null) return null;
    return keys.verified;
  }

  String _subtitle(Device device) {
    final parts = <String>[];
    final ts = device.lastSeenTs;
    parts.add(
      ts == null
          ? 'Never active'
          : PrismFormat.lastSeen(DateTime.fromMillisecondsSinceEpoch(ts)),
    );
    final ip = device.lastSeenIp;
    if (ip != null && ip.isNotEmpty) parts.add(ip);
    return parts.join(' · ');
  }

  Future<void> _verify(Device device) async {
    final keys =
        _client.userDeviceKeys[_client.userID]?.deviceKeys[device.deviceId];
    if (keys == null) return;
    await _guard(() async {
      final request = await keys.startVerification();
      if (mounted) await VerificationScreen.open(context, request);
      if (mounted) setState(() {});
    });
  }

  Future<void> _rename(Device device) async {
    final controller = TextEditingController(text: device.displayName ?? '');
    final name = await showCupertinoDialog<String>(
      context: context,
      builder: (dialog) => CupertinoAlertDialog(
        title: const Text('Rename Session'),
        content: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: CupertinoTextField(
            controller: controller,
            autofocus: true,
            placeholder: 'Session name',
            onSubmitted: (v) => Navigator.pop(dialog, v),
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
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.trim().isEmpty) return;
    await _guard(() async {
      await _client.updateDevice(device.deviceId, displayName: name.trim());
      await _load();
    });
  }

  Future<void> _signOut(List<Device> devices) async {
    if (devices.isEmpty) return;
    final single = devices.length == 1;
    final confirmed = await showCupertinoModalPopup<bool>(
      context: context,
      builder: (sheet) => CupertinoActionSheet(
        title: Text(
          single
              ? 'Sign out “${_name(devices.first)}”?'
              : 'Sign out ${devices.length} other sessions?',
        ),
        message: const Text(
          'Those devices will need to sign in again. Encrypted messages only on those devices may become unreadable there.',
        ),
        actions: [
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(sheet, true),
            child: Text(single ? 'Sign Out' : 'Sign Out All'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(sheet, false),
          child: const Text('Cancel'),
        ),
      ),
    );
    if (confirmed != true) return;
    final ids = devices.map((d) => d.deviceId).toList();
    await _guard(() async {
      final done = await _withAuth(
        (auth) => _client.deleteDevices(ids, auth: auth),
        deviceId: single ? ids.first : null,
      );
      if (done) await _load();
    });
  }

  Future<bool> _withAuth(
    Future<void> Function(AuthenticationData? auth) action, {
    String? deviceId,
  }) async {
    try {
      await action(null);
      return true;
    } on MatrixException catch (e) {
      final flows = e.authenticationFlows;
      final session = e.session;
      if (flows == null || session == null) rethrow;
      final passwordFlow = flows.any(
        (f) =>
            f.stages.length == 1 &&
            f.stages.first == AuthenticationTypes.password,
      );
      if (passwordFlow) {
        final password = await _askPassword();
        if (password == null) return false;
        await action(
          AuthenticationPassword(
            session: session,
            password: password,
            identifier: AuthenticationUserIdentifier(user: _client.userID!),
          ),
        );
        return true;
      }
      return _finishOnWeb(flows, session, action, deviceId: deviceId);
    }
  }

  Future<bool> _finishOnWeb(
    List<AuthenticationFlow> flows,
    String session,
    Future<void> Function(AuthenticationData? auth) action, {
    String? deviceId,
  }) async {
    Uri? target;
    var accountPage = false;
    try {
      final metadata = await _client.getAuthMetadata();
      final manage = metadata.accountManagementUri;
      if (manage != null) {
        accountPage = true;
        target = manage.replace(
          queryParameters: {
            ...manage.queryParameters,
            if (deviceId != null) ...{
              'action': 'org.matrix.session_end',
              'device_id': deviceId,
            } else
              'action': 'org.matrix.sessions_list',
          },
        );
      }
    } catch (_) {}
    if (target == null) {
      final stage = flows.first.stages.first;
      final base = _client.homeserver!;
      target = base.replace(
        path:
            '${base.path.replaceAll(RegExp(r'/+$'), '')}/_matrix/client/v3/auth/${Uri.encodeComponent(stage)}/fallback/web',
        queryParameters: {'session': session},
      );
    }
    await launchUrl(
      target,
      mode: Platform.isIOS || Platform.isAndroid
          ? LaunchMode.inAppBrowserView
          : LaunchMode.externalApplication,
    );
    if (!mounted) return false;
    final finished = await showCupertinoDialog<bool>(
      context: context,
      builder: (dialog) => CupertinoAlertDialog(
        title: const Text('Finish in the Browser'),
        content: Text(
          accountPage
              ? 'Your server manages sessions on its account page. Sign the session out there, then come back.'
              : 'Confirm it’s you on the page that opened, then come back.',
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Done'),
          ),
        ],
      ),
    );
    if (finished != true) return false;
    if (!accountPage) await action(AuthenticationData(session: session));
    return true;
  }

  Future<String?> _askPassword() async {
    final controller = TextEditingController();
    final password = await showCupertinoDialog<String>(
      context: context,
      builder: (dialog) => CupertinoAlertDialog(
        title: const Text('Confirm It’s You'),
        content: Column(
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('Enter your password to sign out sessions.'),
            ),
            CupertinoTextField(
              controller: controller,
              autofocus: true,
              obscureText: true,
              placeholder: 'Password',
              onSubmitted: (v) => Navigator.pop(dialog, v),
            ),
          ],
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(dialog, controller.text),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (password == null || password.isEmpty) return null;
    return password;
  }

  Future<void> _guard(Future<void> Function() task) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await task();
    } on MatrixException catch (e) {
      _alert(
        e.error == MatrixError.M_FORBIDDEN
            ? 'That password isn’t right.'
            : e.errorMessage,
      );
    } catch (e) {
      _alert('Something went wrong. $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _alert(String message) {
    if (!mounted) return;
    showCupertinoDialog<void>(
      context: context,
      builder: (dialog) => CupertinoAlertDialog(
        title: const Text('Couldn’t Finish'),
        content: Text(message),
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

  void _actions(Device device) {
    showCupertinoModalPopup<void>(
      context: context,
      builder: (sheet) => CupertinoActionSheet(
        title: Text(_name(device)),
        message: Text('${device.deviceId} · ${_subtitle(device)}'),
        actions: [
          if (_verified(device) == false)
            CupertinoActionSheetAction(
              onPressed: () {
                Navigator.pop(sheet);
                _verify(device);
              },
              child: const Text('Verify'),
            ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(sheet);
              _rename(device);
            },
            child: const Text('Rename'),
          ),
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () {
              Navigator.pop(sheet);
              _signOut([device]);
            },
            child: const Text('Sign Out'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(sheet),
          child: const Text('Cancel'),
        ),
      ),
    );
  }

  Widget _tile(Device device, {required bool current}) {
    final verified = _verified(device);
    final secondary = CupertinoColors.secondaryLabel.resolveFrom(context);
    return CupertinoListTile(
      padding: const EdgeInsets.fromLTRB(16, 10, 14, 10),
      leadingSize: 36,
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: CupertinoColors.tertiarySystemFill.resolveFrom(context),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Icon(
          _icon(device),
          size: 20,
          color: CupertinoColors.label.resolveFrom(context),
        ),
      ),
      title: Text(_name(device)),
      subtitle: Text(
        current ? 'This device · ${_subtitle(device)}' : _subtitle(device),
        style: TextStyle(color: secondary),
      ),
      additionalInfo: verified == null
          ? null
          : Icon(
              verified
                  ? CupertinoIcons.checkmark_shield_fill
                  : CupertinoIcons.exclamationmark_shield,
              size: 18,
              color: verified
                  ? PrismColors.success
                  : CupertinoColors.systemOrange.resolveFrom(context),
              semanticLabel: verified ? 'Verified' : 'Not verified',
            ),
      trailing: const CupertinoListTileChevron(),
      onTap: _busy
          ? null
          : current
          ? () => _rename(device)
          : () => _actions(device),
    );
  }

  @override
  Widget build(BuildContext context) {
    final devices = _devices;
    final current = _current;
    final others = _others;
    final secondary = CupertinoColors.secondaryLabel.resolveFrom(context);

    return CupertinoPageScaffold(
      backgroundColor: CupertinoColors.systemGroupedBackground,
      child: CustomScrollView(
        slivers: [
          CupertinoSliverNavigationBar(
            largeTitle: const Text('Sessions'),
            previousPageTitle: 'Settings',
            trailing: _busy ? const CupertinoActivityIndicator() : null,
          ),
          CupertinoSliverRefreshControl(onRefresh: _load),
          if (devices == null && _error == null)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: CupertinoActivityIndicator()),
            )
          else if (_error != null)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!, style: TextStyle(color: secondary)),
                    CupertinoButton(
                      onPressed: () {
                        setState(() => _error = null);
                        _load();
                      },
                      child: const Text('Try Again'),
                    ),
                  ],
                ),
              ),
            )
          else ...[
            if (current != null)
              SliverToBoxAdapter(
                child: CupertinoListSection.insetGrouped(
                  header: const Text('THIS DEVICE'),
                  children: [_tile(current, current: true)],
                ),
              ),
            SliverToBoxAdapter(
              child: CupertinoListSection.insetGrouped(
                header: Text('OTHER SESSIONS (${others.length})'),
                footer: Text(
                  'Don’t recognise a session? Sign it out and change your password.',
                  style: TextStyle(color: secondary, fontSize: 13),
                ),
                children: others.isEmpty
                    ? [
                        CupertinoListTile(
                          title: Text(
                            'You’re only signed in here.',
                            style: TextStyle(color: secondary),
                          ),
                        ),
                      ]
                    : [for (final d in others) _tile(d, current: false)],
              ),
            ),
            if (others.length > 1)
              SliverToBoxAdapter(
                child: CupertinoListSection.insetGrouped(
                  children: [
                    CupertinoListTile(
                      title: const Center(
                        child: Text(
                          'Sign Out All Other Sessions',
                          style: TextStyle(color: CupertinoColors.systemRed),
                        ),
                      ),
                      onTap: _busy ? null : () => _signOut(others),
                    ),
                  ],
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ],
        ],
      ),
    );
  }
}
