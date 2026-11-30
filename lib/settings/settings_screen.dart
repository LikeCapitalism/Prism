import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:matrix/encryption.dart';
import 'package:image_picker/image_picker.dart';
import 'package:matrix/matrix.dart';

import '../services/matrix_bootstrap.dart';
import '../state/app_state.dart';
import '../theme/palette.dart';
import '../widgets/avatar.dart';
import '../widgets/qr.dart';
import '../services/push_service.dart';
import '../services/app_lock.dart';
import '../services/app_icon.dart';
import 'admin_screen.dart';
import 'app_icon_screen.dart';
import 'update_ui.dart';
import 'recovery.dart';
import 'sessions_screen.dart';
import 'verification_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late Future<Profile> _profile;
  bool _uploadingAvatar = false;
  late Future<bool> _needsUnlock;
  late Future<bool> _needsSetup;

  @override
  void initState() {
    super.initState();
    final client = PrismScope.read(context).client;
    _profile = client.fetchOwnProfile();
    _needsUnlock = _checkUnlock(client);
    _needsSetup = _checkSetup(client);
    AppLock.available().then((kind) {
      if (mounted) setState(() => _biometric = kind);
    });
  }

  Future<bool> _checkSetup(Client client) async {
    if (!client.encryptionEnabled) return false;
    try {
      final state = await client.getCryptoIdentityState();
      return !state.initialized;
    } catch (_) {
      return false;
    }
  }

  Future<void> _setupRecovery() async {
    final client = PrismScope.read(context).client;
    final done = await setUpRecovery(context, client);
    if (!mounted || !done) return;
    setState(() {
      _needsSetup = _checkSetup(client);
      _needsUnlock = _checkUnlock(client);
    });
  }

  Future<bool> _checkUnlock(Client client) async {
    if (!client.encryptionEnabled) return false;
    try {
      final state = await client.getCryptoIdentityState();
      return state.initialized && !state.connected;
    } catch (_) {
      return false;
    }
  }

  void _reloadProfile() {
    final client = PrismScope.read(context).client;
    setState(
      () => _profile = client.getProfileFromUserId(
        client.userID!,
        maxCacheAge: Duration.zero,
      ),
    );
  }

  bool get _hasCamera => Platform.isIOS || Platform.isAndroid;

  void _photoActions(Profile profile) {
    showCupertinoModalPopup<void>(
      context: context,
      builder: (sheet) => CupertinoActionSheet(
        title: const Text('Profile Picture'),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(sheet);
              _pickAvatar(ImageSource.gallery);
            },
            child: const Text('Choose Photo'),
          ),
          if (_hasCamera)
            CupertinoActionSheetAction(
              onPressed: () {
                Navigator.pop(sheet);
                _pickAvatar(ImageSource.camera);
              },
              child: const Text('Take Photo'),
            ),
          if (profile.avatarUrl != null)
            CupertinoActionSheetAction(
              isDestructiveAction: true,
              onPressed: () {
                Navigator.pop(sheet);
                _setAvatar(null);
              },
              child: const Text('Remove Photo'),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(sheet),
          child: const Text('Cancel'),
        ),
      ),
    );
  }

  Future<void> _pickAvatar(ImageSource source) async {
    final XFile? picked;
    try {
      picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 88,
        requestFullMetadata: false,
      );
    } catch (e) {
      _notice(
        'Couldn’t open photos',
        'Check that Prism is allowed to use your photos or camera.',
      );
      return;
    }
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    await _setAvatar(
      MatrixImageFile(
        bytes: bytes,
        name: picked.name,
        mimeType: picked.mimeType,
      ),
    );
  }

  Future<void> _setAvatar(MatrixFile? file) async {
    final client = PrismScope.read(context).client;
    setState(() => _uploadingAvatar = true);
    try {
      await client.setAvatar(file);
      if (mounted) _reloadProfile();
    } catch (e) {
      if (mounted) _notice('Couldn’t update your picture', 'Please try again.');
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  Future<void> _editName(Profile profile) async {
    final client = PrismScope.read(context).client;
    final controller = TextEditingController(text: profile.displayName ?? '');
    final name = await showCupertinoDialog<String>(
      context: context,
      builder: (dialog) => CupertinoAlertDialog(
        title: const Text('Display Name'),
        content: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: CupertinoTextField(
            controller: controller,
            autofocus: true,
            placeholder: 'Your name',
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
    await client.setProfileField(client.userID!, 'displayname', {
      'displayname': name.trim(),
    });
    _reloadProfile();
  }

  BiometricKind? _biometric;

  Future<void> _toggleLock(bool value) async {
    final state = PrismScope.read(context);
    final kind = _biometric;
    if (kind == null) return;
    final ok = await AppLock.authenticate(
      value
          ? 'Turn on ${AppLock.label(kind)} for Prism'
          : 'Turn off ${AppLock.label(kind)} for Prism',
    );
    if (ok) await state.setAppLockEnabled(value);
  }

  bool get _ownDeviceUnverified {
    final client = PrismScope.read(context).client;
    final keys = client.userDeviceKeys[client.userID];
    if (keys == null || !client.encryptionEnabled) return false;
    if (keys.deviceKeys.length < 2) return false;
    return keys.deviceKeys[client.deviceID]?.verified == false;
  }

  Future<void> _verifyThisDevice() async {
    final client = PrismScope.read(context).client;
    final keys = client.userDeviceKeys[client.userID];
    if (keys == null) return;
    try {
      final request = await keys.startVerification();
      if (mounted) await VerificationScreen.open(context, request);
      if (mounted) setState(() {});
    } catch (_) {
      _notice(
        'Couldn’t start verification',
        'Make sure another of your devices is online.',
      );
    }
  }

  Future<void> _choosePushApp() async {
    final apps = await PushService.distributors();
    if (!mounted) return;
    if (apps.isEmpty) {
      _notice(
        'Install a push app',
        'Install ntfy from F-Droid or Google Play, then come back here. It delivers Prism notifications while the app is closed.',
      );
      return;
    }
    final picked = await showCupertinoModalPopup<String>(
      context: context,
      builder: (sheet) => CupertinoActionSheet(
        title: const Text('Deliver notifications with'),
        actions: [
          for (final app in apps)
            CupertinoActionSheetAction(
              onPressed: () => Navigator.pop(sheet, app),
              child: Text(app),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(sheet),
          child: const Text('Cancel'),
        ),
      ),
    );
    if (picked == null) return;
    await PushService.useDistributor(picked);
    if (mounted) setState(() {});
  }

  Future<void> _unlock() async {
    final client = PrismScope.read(context).client;
    final controller = TextEditingController();
    final key = await showCupertinoDialog<String>(
      context: context,
      builder: (dialog) => CupertinoAlertDialog(
        title: const Text('Unlock Message History'),
        content: Column(
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Enter the recovery key or passphrase you saved when you set up encryption.',
              ),
            ),
            CupertinoTextField(
              controller: controller,
              autofocus: true,
              obscureText: true,
              placeholder: 'Recovery key',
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
            child: const Text('Unlock'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (key == null || key.trim().isEmpty || !mounted) return;
    try {
      await client.restoreCryptoIdentity(key.trim());
      if (!mounted) return;
      setState(() => _needsUnlock = Future.value(false));
      _notice('Unlocked', 'Your encrypted messages will now load.');
    } catch (e) {
      if (mounted) {
        _notice('Couldn’t unlock', 'Check the key and try again.');
      }
    }
  }

  void _notice(String title, String body) {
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

  Future<void> _signOut() async {
    final client = PrismScope.read(context).client;
    final confirmed = await showCupertinoModalPopup<bool>(
      context: context,
      builder: (sheet) => CupertinoActionSheet(
        title: const Text('Sign out of Prism?'),
        message: const Text(
          'Encrypted messages on this device can’t be read again unless you have a recovery key.',
        ),
        actions: [
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(sheet, true),
            child: const Text('Sign Out'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(sheet, false),
          child: const Text('Cancel'),
        ),
      ),
    );
    if (confirmed != true) return;
    try {
      await client.logout();
    } catch (e) {
      Logs().w('Logout failed', e);
      await client.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = PrismScope.of(context);
    final client = state.client;
    final accent = state.accent;
    final secondary = CupertinoColors.secondaryLabel.resolveFrom(context);

    return CupertinoPageScaffold(
      backgroundColor: CupertinoColors.systemGroupedBackground,
      child: CustomScrollView(
        slivers: [
          CupertinoSliverNavigationBar(
            largeTitle: const Text('Settings'),
            automaticallyImplyLeading: !widget.embedded,
          ),
          SliverToBoxAdapter(
            child: FutureBuilder<Profile>(
              future: _profile,
              builder: (context, snapshot) {
                final profile = snapshot.data;
                final name =
                    profile?.displayName ?? client.userID?.localpart ?? '';
                return CupertinoListSection.insetGrouped(
                  children: [
                    CupertinoListTile(
                      padding: const EdgeInsets.fromLTRB(16, 12, 14, 12),
                      leadingSize: 60,
                      leading: GestureDetector(
                        onTap: profile == null || _uploadingAvatar
                            ? null
                            : () => _photoActions(profile),
                        child: Semantics(
                          button: true,
                          label: 'Change profile picture',
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              PrismAvatar(
                                key: ValueKey(profile?.avatarUrl),
                                name: name,
                                mxc: profile?.avatarUrl,
                                client: client,
                                size: 60,
                              ),
                              if (_uploadingAvatar)
                                Container(
                                  width: 60,
                                  height: 60,
                                  decoration: const BoxDecoration(
                                    color: Color(0x88000000),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const CupertinoActivityIndicator(
                                    color: Color(0xFFFFFFFF),
                                  ),
                                ),
                              Positioned(
                                right: -2,
                                bottom: -2,
                                child: Container(
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    color: accent.color,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: CupertinoColors
                                          .secondarySystemGroupedBackground
                                          .resolveFrom(context),
                                      width: 2,
                                    ),
                                  ),
                                  child: Icon(
                                    CupertinoIcons.camera_fill,
                                    size: 12,
                                    color: accent.on,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      title: Text(
                        name,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(client.userID ?? ''),
                      trailing: const CupertinoListTileChevron(),
                      onTap: profile == null ? null : () => _editName(profile),
                    ),
                  ],
                );
              },
            ),
          ),
          SliverToBoxAdapter(
            child: CupertinoListSection.insetGrouped(
              header: const Text('ACCOUNTS'),
              children: [
                for (final account in state.signedInClients)
                  CupertinoListTile(
                    leadingSize: 32,
                    leading: PrismAvatar(
                      name: account.userID?.localpart ?? '?',
                      client: account,
                      size: 32,
                    ),
                    title: Text(account.userID ?? ''),
                    trailing: identical(account, client)
                        ? Icon(
                            CupertinoIcons.checkmark_alt,
                            color: accent.color,
                          )
                        : null,
                    onTap: identical(account, client)
                        ? null
                        : () => state.switchTo(account),
                  ),
                CupertinoListTile(
                  leading: Icon(
                    CupertinoIcons.person_crop_circle_badge_plus,
                    color: accent.color,
                  ),
                  title: Text(
                    'Add Account',
                    style: TextStyle(color: accent.color),
                  ),
                  onTap: state.addAccount,
                ),
              ],
            ),
          ),
          SliverToBoxAdapter(
            child: CupertinoListSection.insetGrouped(
              header: const Text('APPEARANCE'),
              children: [
                CupertinoListTile(
                  leading: _TileIcon(
                    icon: CupertinoIcons.paintbrush_fill,
                    color: accent.color,
                  ),
                  title: const Text('Color'),
                  additionalInfo: Text(accent.name),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (final option in state.accents)
                        Semantics(
                          button: true,
                          selected: option == accent,
                          label: option.name,
                          child: GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              state.setAccent(option);
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              width: 34,
                              height: 34,
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: option == accent
                                      ? CupertinoColors.label.resolveFrom(
                                          context,
                                        )
                                      : const Color(0x00000000),
                                  width: 2,
                                ),
                              ),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: option.color,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: CupertinoColors.separator
                                        .resolveFrom(context),
                                    width: 0.5,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  child: SizedBox(
                    width: double.infinity,
                    child: CupertinoSlidingSegmentedControl<ThemeChoice>(
                      groupValue: state.theme,
                      onValueChanged: (v) {
                        if (v != null) state.setTheme(v);
                      },
                      children: const {
                        ThemeChoice.system: Text('Automatic'),
                        ThemeChoice.light: Text('Light'),
                        ThemeChoice.dark: Text('Dark'),
                      },
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 14),
                  child: SizedBox(
                    width: double.infinity,
                    child: CupertinoSlidingSegmentedControl<BubbleStyle>(
                      groupValue: state.bubbleStyle,
                      onValueChanged: (v) {
                        if (v != null) state.setBubbleStyle(v);
                      },
                      children: const {
                        BubbleStyle.solid: Text('Solid'),
                        BubbleStyle.gradient: Text('Gradient'),
                        BubbleStyle.prism: Text('Prism'),
                      },
                    ),
                  ),
                ),
                CupertinoListTile(
                  leading: Image.asset(
                    AppIcon.asset(state.accent.name, state.iconMood),
                    width: 32,
                    height: 32,
                  ),
                  title: const Text('App Icon'),
                  additionalInfo: Text(AppIcon.label(state.iconMood)),
                  trailing: const CupertinoListTileChevron(),
                  onTap: () => Navigator.of(context).push(
                    CupertinoPageRoute<void>(
                      builder: (_) => const AppIconScreen(),
                    ),
                  ),
                ),
              ],
            ),
          ),
          SliverToBoxAdapter(
            child: CupertinoListSection.insetGrouped(
              header: const Text('NOTIFICATIONS'),
              footer: Text(
                'Alerts for new messages while Prism is running. Mute single chats in their details.',
                style: TextStyle(color: secondary, fontSize: 13),
              ),
              children: [
                CupertinoListTile(
                  leading: const _TileIcon(
                    icon: CupertinoIcons.bell_fill,
                    color: Color(0xFFFF3B30),
                  ),
                  title: const Text('Show Notifications'),
                  trailing: CupertinoSwitch(
                    value: state.notificationsEnabled,
                    activeTrackColor: PrismColors.success,
                    onChanged: state.setNotificationsEnabled,
                  ),
                ),
                if (PushService.supported)
                  CupertinoListTile(
                    leading: const _TileIcon(
                      icon: CupertinoIcons.antenna_radiowaves_left_right,
                      color: Color(0xFFFF9500),
                    ),
                    title: const Text('Background Push'),
                    additionalInfo: Text(
                      PushService.distributor == null
                          ? 'Not set up'
                          : PushService.distributor!.split('.').last,
                    ),
                    trailing: const CupertinoListTileChevron(),
                    onTap: _choosePushApp,
                  ),
              ],
            ),
          ),
          SliverToBoxAdapter(
            child: FutureBuilder<bool>(
              future: _needsUnlock,
              builder: (context, snapshot) {
                final needsUnlock = snapshot.data ?? false;
                return CupertinoListSection.insetGrouped(
                  header: const Text('PRIVACY'),
                  footer: needsUnlock
                      ? Text(
                          'Older encrypted messages are locked on this device.',
                          style: TextStyle(color: secondary, fontSize: 13),
                        )
                      : null,
                  children: [
                    CupertinoListTile(
                      leading: const _TileIcon(
                        icon: CupertinoIcons.lock_shield_fill,
                        color: PrismColors.success,
                      ),
                      title: const Text('End-to-End Encryption'),
                      additionalInfo: Text(
                        client.encryptionEnabled &&
                                MatrixBootstrap.encryptionAvailable
                            ? 'On'
                            : 'Unavailable',
                      ),
                    ),
                    if (_biometric != null)
                      CupertinoListTile(
                        leading: const _TileIcon(
                          icon: CupertinoIcons.lock_fill,
                          color: Color(0xFF5856D6),
                        ),
                        title: Text('${AppLock.label(_biometric!)} Lock'),
                        trailing: CupertinoSwitch(
                          value: state.appLockEnabled,
                          activeTrackColor: PrismColors.success,
                          onChanged: _toggleLock,
                        ),
                      ),
                    if (_ownDeviceUnverified)
                      CupertinoListTile(
                        leading: const _TileIcon(
                          icon: CupertinoIcons.checkmark_shield_fill,
                          color: Color(0xFF007AFF),
                        ),
                        title: const Text('Verify This Device'),
                        trailing: const CupertinoListTileChevron(),
                        onTap: _verifyThisDevice,
                      ),
                    FutureBuilder<bool>(
                      future: _needsSetup,
                      builder: (context, setup) => setup.data == true
                          ? CupertinoListTile(
                              leading: const _TileIcon(
                                icon: CupertinoIcons.cloud_upload_fill,
                                color: Color(0xFFFF9500),
                              ),
                              title: const Text('Set Up Recovery'),
                              subtitle: const Text(
                                'Back up your encryption keys',
                              ),
                              trailing: const CupertinoListTileChevron(),
                              onTap: _setupRecovery,
                            )
                          : const SizedBox.shrink(),
                    ),
                    if (needsUnlock)
                      CupertinoListTile(
                        leading: const _TileIcon(
                          icon: CupertinoIcons.lock_open_fill,
                          color: Color(0xFFFF9500),
                        ),
                        title: const Text('Unlock Message History'),
                        trailing: const CupertinoListTileChevron(),
                        onTap: _unlock,
                      ),
                  ],
                );
              },
            ),
          ),
          SliverToBoxAdapter(
            child: FutureBuilder<bool>(
              future: ServerAdmin.isAdmin(client),
              builder: (context, snapshot) => snapshot.data == true
                  ? CupertinoListSection.insetGrouped(
                      header: const Text('SERVER'),
                      children: [
                        CupertinoListTile(
                          leading: const _TileIcon(
                            icon: CupertinoIcons.wrench_fill,
                            color: Color(0xFF8E8E93),
                          ),
                          title: const Text('Server Admin'),
                          trailing: const CupertinoListTileChevron(),
                          onTap: () => Navigator.of(context).push(
                            CupertinoPageRoute<void>(
                              builder: (_) => const AdminScreen(),
                            ),
                          ),
                        ),
                      ],
                    )
                  : const SizedBox.shrink(),
            ),
          ),
          const SliverToBoxAdapter(child: UpdateSection()),
          SliverToBoxAdapter(
            child: CupertinoListSection.insetGrouped(
              header: const Text('ACCOUNT'),
              children: [
                CupertinoListTile(
                  leading: const _TileIcon(
                    icon: CupertinoIcons.at,
                    color: Color(0xFF007AFF),
                  ),
                  title: const Text('Matrix ID'),
                  additionalInfo: Text(client.userID ?? ''),
                  onTap: () => Clipboard.setData(
                    ClipboardData(text: client.userID ?? ''),
                  ),
                ),
                CupertinoListTile(
                  leading: const _TileIcon(
                    icon: CupertinoIcons.qrcode,
                    color: Color(0xFF34C759),
                  ),
                  title: const Text('My QR Code'),
                  trailing: const CupertinoListTileChevron(),
                  onTap: () => Navigator.of(context).push(
                    CupertinoPageRoute<void>(
                      builder: (_) => MyQrScreen(
                        userId: client.userID ?? '',
                        name: client.userID?.localpart ?? '',
                      ),
                    ),
                  ),
                ),
                CupertinoListTile(
                  leading: const _TileIcon(
                    icon: CupertinoIcons.cloud_fill,
                    color: Color(0xFF30B0C7),
                  ),
                  title: const Text('Server'),
                  additionalInfo: Text(client.homeserver?.host ?? ''),
                ),
                CupertinoListTile(
                  leading: const _TileIcon(
                    icon: CupertinoIcons.device_laptop,
                    color: Color(0xFF8E8E93),
                  ),
                  title: const Text('This Device'),
                  additionalInfo: Text(client.deviceID ?? ''),
                ),
                CupertinoListTile(
                  leading: const _TileIcon(
                    icon: CupertinoIcons.rectangle_stack_person_crop_fill,
                    color: Color(0xFF5856D6),
                  ),
                  title: const Text('Sessions'),
                  trailing: const CupertinoListTileChevron(),
                  onTap: () => Navigator.of(context).push(
                    CupertinoPageRoute<void>(
                      builder: (_) => const SessionsScreen(),
                    ),
                  ),
                ),
              ],
            ),
          ),
          SliverToBoxAdapter(
            child: CupertinoListSection.insetGrouped(
              children: [
                CupertinoListTile(
                  leading: _TileIcon(
                    icon: CupertinoIcons.sparkles,
                    color: accent.color,
                  ),
                  title: const Text('Take the Tour Again'),
                  trailing: const CupertinoListTileChevron(),
                  onTap: state.replayOnboarding,
                ),
              ],
            ),
          ),
          SliverToBoxAdapter(
            child: CupertinoListSection.insetGrouped(
              children: [
                CupertinoListTile(
                  title: const Center(
                    child: Text(
                      'Sign Out',
                      style: TextStyle(color: CupertinoColors.systemRed),
                    ),
                  ),
                  onTap: _signOut,
                ),
              ],
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              child: Text(
                'Prism 1.0.0\nMade by LikeCapitalism',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: secondary, height: 1.4),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TileIcon extends StatelessWidget {
  const _TileIcon({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 29,
      height: 29,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Icon(icon, color: onColor(color), size: 18),
    );
  }
}
