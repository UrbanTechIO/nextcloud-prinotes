import '../../tour/tour.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../../auth/presentation/connect_helper.dart';
import 'background_picker.dart';
import '../../todo/providers/todo_provider.dart';
import '../../todo/reminders/reminder_settings.dart';
import '../../update/update_checker.dart';
import '../../update/update_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/glass.dart';
import '../../../data/remote/api_client.dart';
import '../../auth/providers/auth_provider.dart';
import 'package:local_auth/local_auth.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _storage = const FlutterSecureStorage();
  final _localAuth = LocalAuthentication();
  bool _lockEnabled = false;
  String _lockType = 'pin';
  bool _biometricAvailable = false;
  String _serverUrl = '';
  String _username = '';
  ThemeMode _themeMode = ThemeMode.system;
  bool? _ncReminders; // null: not loaded / offline
  bool _checkingUpdate = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final lockEnabled = await _storage.read(key: AppConstants.appLockEnabledKey);
    final lockType = await _storage.read(key: AppConstants.appLockTypeKey);
    final serverUrl = await _storage.read(key: AppConstants.serverUrlKey);
    final username = await _storage.read(key: AppConstants.usernameKey);
    final hasBio = await _localAuth.canCheckBiometrics || await _localAuth.isDeviceSupported();
    final themeMode = ref.read(themeModeProvider);

    ReminderSettings(ref.read(apiClientProvider)).loadNextcloudReminders().then((v) {
      if (mounted) setState(() => _ncReminders = v);
    });

    setState(() {
      _lockEnabled = lockEnabled == 'true';
      _lockType = lockType ?? 'pin';
      _serverUrl = serverUrl ?? '';
      _username = username ?? '';
      _biometricAvailable = hasBio;
      _themeMode = themeMode;
    });
  }

  @override
  Widget build(BuildContext context) {
    final glass = ref.watch(glassProvider);
    return Scaffold(
      extendBodyBehindAppBar: glass.glass,
      appBar: GlassAppBar(settings: glass, title: const Text('Settings')),
      // Grouped by what they are about, one tab each.
      body: DefaultTabController(
        length: 5,
        child: Column(children: [
          SizedBox(height: GlassAppBar.bodyTopInset(context, glass)),
          TourOnFirstVisit(id: 'settings', steps: _settingsTour, child: const SizedBox.shrink()),
          // The five tabs share the width, so all of them are always in view.
          TabBar(
            labelPadding: EdgeInsets.zero,
            tabs: [
              Tab(key: _sAccount, text: 'Account'),
              Tab(key: _sSecurity, text: 'Security'),
              Tab(key: _sTasks, text: 'Tasks'),
              Tab(key: _sLook, text: 'Look'),
              Tab(key: _sAbout, text: 'About'),
            ],
          ),
          Expanded(
            child: TabBarView(children: [
              _tab([
                // Account section
                ListTile(
                  leading: const Icon(Icons.cloud_outlined),
                  title: const Text('Server'),
                  subtitle: Text(_serverUrl),
                ),
                ListTile(
                  leading: const Icon(Icons.person_outline),
                  title: const Text('Username'),
                  subtitle: Text(_username),
                ),
                ListTile(
                  leading: const Icon(Icons.key_outlined),
                  title: const Text('Update app password'),
                  subtitle: const Text('Use after regenerating a Nextcloud app password'),
                  onTap: _updateAppPassword,
                ),
                ListTile(
                  leading: const Icon(Icons.logout),
                  title: const Text('Sign out'),
                  onTap: _signOut,
                ),
              ]),
              _tab([
                // Security section
                SwitchListTile(
                  secondary: const Icon(Icons.lock_outline),
                  title: const Text('App lock'),
                  subtitle: const Text('Require PIN or biometric to open PriNotes'),
                  value: _lockEnabled,
                  onChanged: _toggleLock,
                ),
                if (_lockEnabled) ...[
                  ListTile(
                    leading: const Icon(Icons.pin_outlined),
                    title: const Text('Change PIN'),
                    onTap: _changePIN,
                  ),
                  SwitchListTile(
                    secondary: const Icon(Icons.fingerprint),
                    title: const Text('Biometric unlock'),
                    subtitle: _biometricAvailable
                        ? null
                        : const Text('Enroll a fingerprint or face in device settings first'),
                    value: _lockType == 'biometric' || _lockType == 'both',
                    onChanged: _toggleBiometric,
                  ),
                ],
              ]),
              _tab([
                // Reminders
                _sectionHeader('Reminders'),
                SwitchListTile(
                  secondary: const Icon(Icons.notifications_active_outlined),
                  title: const Text('Also notify through Nextcloud'),
                  subtitle: Text(_ncReminders == null
                      ? 'Needs a connection to the server'
                      : 'To-Do reminders always come from PriNotes. Turn this on to also get one in the Nextcloud app.'),
                  value: _ncReminders ?? false,
                  onChanged: _ncReminders == null
                      ? null
                      : (v) async {
                          setState(() => _ncReminders = v);
                          final ok = await ReminderSettings(ref.read(apiClientProvider)).saveNextcloudReminders(v);
                          if (!ok && mounted) {
                            setState(() => _ncReminders = !v);
                            ScaffoldMessenger.of(context)
                                .showSnackBar(const SnackBar(content: Text('Could not save. Check your connection')));
                          }
                        },
                ),

                _sectionHeader('Missed tasks'),
                SwitchListTile(
                  secondary: const Icon(Icons.warning_amber_rounded),
                  title: const Text('Missed tasks card'),
                  subtitle: const Text('Glowing card for tasks past their due date, on the Notes and To-Do pages'),
                  value: ref.watch(missedCardProvider),
                  onChanged: (v) {
                    ref.read(missedCardProvider.notifier).state = v;
                    saveMissedCard(v);
                  },
                ),
              ]),
              _tab([
                // Appearance
                _sectionHeader('Theme'),
                _themeOption(glass, ThemeStyle.classic, 'Classic', 'Navy, solid', const Color(0xFF1E293B)),
                _themeOption(glass, ThemeStyle.frosted, 'Frosted Glass', 'Blurred bar and cards', null),
                _themeOption(glass, ThemeStyle.liquid, 'Liquid Glass', 'Floating glass capsules', null),
                if (glass.glass) ...[
                  _opacitySlider(
                    'Header bar transparency',
                    glass.headerOpacity,
                    ref.read(glassProvider.notifier).setHeaderOpacity,
                  ),
                  _opacitySlider(
                    'Card transparency (notes and tasks)',
                    glass.cardOpacity,
                    ref.read(glassProvider.notifier).setCardOpacity,
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Text('0% is solid. Higher values show more of the background through the glass.',
                        style: TextStyle(fontSize: 12, color: Colors.grey)),
                  ),
                  _sectionHeader('Background'),
                  BackgroundRow(onPickPhoto: _pickImage),
                ],
                ListTile(
                  leading: const Icon(Icons.brightness_6_outlined),
                  title: const Text('Light / dark mode'),
                  subtitle: glass.glass ? const Text('The glass themes are always dark') : null,
                  enabled: !glass.glass,
                  trailing: DropdownButton<ThemeMode>(
                    value: _themeMode,
                    underline: const SizedBox(),
                    items: const [
                      DropdownMenuItem(value: ThemeMode.system, child: Text('System')),
                      DropdownMenuItem(value: ThemeMode.light, child: Text('Light')),
                      DropdownMenuItem(value: ThemeMode.dark, child: Text('Dark')),
                    ],
                    onChanged: glass.glass
                        ? null
                        : (mode) {
                            if (mode == null) return;
                            setState(() => _themeMode = mode);
                            ref.read(themeModeProvider.notifier).state = mode;
                          },
                  ),
                ),
              ]),
              _tab([
                // Updates
                _sectionHeader('Updates'),
                ListTile(
                  leading: _checkingUpdate
                      ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.system_update_outlined),
                  title: const Text('Check for updates'),
                  subtitle: Text(ref.watch(availableUpdateProvider) != null
                      ? 'Version ${ref.watch(availableUpdateProvider)!.version} is available'
                      : 'Looks for a new release on GitHub'),
                  onTap: _checkingUpdate
                      ? null
                      : () async {
                          setState(() => _checkingUpdate = true);
                          try {
                            await checkForUpdateManually(context, ref);
                          } finally {
                            if (mounted) setState(() => _checkingUpdate = false);
                          }
                        },
                ),

                // About
                _sectionHeader('About'),
                ListTile(
                  leading: const Icon(Icons.info_outline),
                  title: const Text('Version'),
                  subtitle: FutureBuilder<PackageInfo>(
                    future: PackageInfo.fromPlatform(),
                    builder: (_, snap) => Text(snap.hasData ? snap.data!.version : ''),
                  ),
                ),
                const ListTile(
                  leading: Icon(Icons.code),
                  title: Text('PriNotes'),
                  subtitle: Text('Open source note-taking for Nextcloud'),
                ),
                ListTile(
                  leading: const Icon(Icons.tour_outlined),
                  title: const Text('Replay app tour'),
                  subtitle: const Text('Show the tips on each page again'),
                  onTap: () async {
                    await ref.read(tourSeenProvider.notifier).replayAll();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('The tips will show again on each page')));
                  },
                ),

              ]),
            ]),
          ),
        ]),
      ),
    );
  }

  // ── Guided tour ─────────────────────────────────────────────────────────────
  final _sAccount = GlobalKey(), _sSecurity = GlobalKey(), _sTasks = GlobalKey(), _sLook = GlobalKey(), _sAbout = GlobalKey();

  List<TourStep> _settingsTour() => [
        TourStep(_sAccount, 'Account', 'Your Nextcloud server and user, a new app password, and signing out.'),
        TourStep(_sSecurity, 'Security', 'Lock PriNotes with a PIN or your fingerprint. Single notes can have their own lock.'),
        TourStep(_sTasks, 'Tasks', 'Reminder settings, and the missed tasks card.'),
        TourStep(_sLook, 'Look', 'Classic, Frosted or Liquid Glass, how see-through the cards are, and the background.'),
        TourStep(_sAbout, 'About', 'Check for updates, and Replay app tour to see these tips again.'),
      ];

  Widget _tab(List<Widget> children) => ListView(padding: const EdgeInsets.only(bottom: 40), children: children);

  Widget _themeOption(GlassSettings glass, ThemeStyle style, String title, String subtitle, Color? solid) {
    final selected = glass.style == style;
    return ListTile(
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(style == ThemeStyle.liquid ? 18 : 9),
          color: solid,
          gradient: solid == null
              ? const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF2563EB), Color(0xFF7C3AED), Color(0xFFF59E0B)],
                )
              : null,
          border: Border.all(color: Colors.white24),
        ),
      ),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: Icon(
        selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
        color: selected ? Theme.of(context).colorScheme.primary : null,
      ),
      onTap: () => ref.read(glassProvider.notifier).setStyle(style),
    );
  }

  Future<void> _pickImage() async {
    try {
      final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 88);
      if (f == null) return;
      await ref.read(glassProvider.notifier).setCustomImage(f.path);
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not use that image')));
    }
  }

  Widget _opacitySlider(String label, double value, void Function(double) onChanged) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(label),
          Text('${transparencyPercent(value)}%'),
        ]),
        // Shown as transparency (0% = solid); the setting itself is the opacity.
        Slider(
          value: 1 - value,
          onChanged: (t) => onChanged(opacityFromTransparency(t)),
          onChangeEnd: (_) => ref.read(glassProvider.notifier).save(),
        ),
      ]),
    );
  }

  Widget _sectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: Colors.grey.shade500,
          letterSpacing: 0.8,
        ),
      ),
    );
  }

  Future<void> _toggleLock(bool value) async {
    if (value) {
      // Set PIN first
      await _changePIN();
    } else {
      await ref.read(authStateProvider.notifier).disableLock();
      setState(() => _lockEnabled = false);
    }
  }

  Future<void> _changePIN() async {
    final pinCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    String? error;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Set App PIN'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Enter a PIN (4-8 digits) to protect the app.', style: TextStyle(fontSize: 13)),
              const SizedBox(height: 12),
              TextField(
                controller: pinCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 8,
                decoration: const InputDecoration(labelText: 'New PIN'),
              ),
              TextField(
                controller: confirmCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 8,
                decoration: const InputDecoration(labelText: 'Confirm PIN'),
              ),
              if (error != null) Text(error!, style: const TextStyle(color: Colors.red, fontSize: 12)),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                if (pinCtrl.text.length < 4) {
                  setDialogState(() => error = 'PIN must be at least 4 digits');
                  return;
                }
                if (pinCtrl.text != confirmCtrl.text) {
                  setDialogState(() => error = 'PINs do not match');
                  return;
                }
                await ref.read(authStateProvider.notifier).setPin(pinCtrl.text);
                setState(() {
                  _lockEnabled = true;
                  _lockType = 'pin';
                });
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Set PIN'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _toggleBiometric(bool value) async {
    if (value) {
      final ok = await _localAuth.authenticate(
        localizedReason: 'Enable biometric unlock for PriNotes',
      );
      if (ok) {
        await ref.read(authStateProvider.notifier).enableBiometric();
        setState(() => _lockType = 'biometric');
      }
    } else {
      setState(() => _lockType = 'pin');
      await _storage.write(key: AppConstants.appLockTypeKey, value: 'pin');
    }
  }

  Future<void> _updateAppPassword() async {
    final pwCtrl = TextEditingController();
    String? errorMsg;
    var showPassword = false;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Update App Password'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Generate a new app password in Nextcloud (Settings → Security → App passwords) then paste it here.',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: pwCtrl,
                obscureText: !showPassword,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: 'New app password',
                  suffixIcon: IconButton(
                    icon: Icon(showPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                    tooltip: showPassword ? 'Hide password' : 'Show password',
                    onPressed: () => setDialogState(() => showPassword = !showPassword),
                  ),
                ),
                onChanged: (_) {
                  if (errorMsg != null) setDialogState(() => errorMsg = null);
                },
              ),
              if (errorMsg != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(errorMsg!, style: const TextStyle(color: Colors.red, fontSize: 12)),
                ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final pw = pwCtrl.text.trim();
                if (pw.isEmpty) {
                  setDialogState(() => errorMsg = 'Password cannot be empty');
                  return;
                }
                // Test connection before saving
                final api = ref.read(apiClientProvider);
                final result = await connectAskingTrust(ctx, api, _serverUrl, _username, pw);
                if (!ctx.mounted) return;
                if (!result.ok) {
                  setDialogState(() => errorMsg = result.message);
                  return;
                }
                await _storage.write(key: AppConstants.appPasswordKey, value: pw);
                api.reset(); // force Dio to re-read the new password
                if (ctx.mounted) Navigator.pop(ctx, true);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('App password updated — sync will resume')),
      );
    }
  }

  Future<void> _signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text('All local data will be cleared. Make sure everything is synced.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      ref.read(apiClientProvider).reset(); // clear cached credentials before logout
      await ref.read(authStateProvider.notifier).logout();
      if (mounted) context.go('/setup');
    }
  }
}
