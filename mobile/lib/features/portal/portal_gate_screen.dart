import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:private_connect/core/config/app_config.dart';
import 'package:private_connect/features/authentication/presentation/auth_provider.dart';
import 'package:private_connect/features/portal/portal_provider.dart';

class PortalGateScreen extends ConsumerStatefulWidget {
  const PortalGateScreen({super.key});

  @override
  ConsumerState<PortalGateScreen> createState() => _PortalGateScreenState();
}

class _PortalGateScreenState extends ConsumerState<PortalGateScreen> {
  final _usernameCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  bool _hasStudyAccount = false;
  bool _isCreatingAccount = false;
  bool _isLoading = true;
  bool _obscurePin = true;
  String? _savedUsername;
  String? _savedPin;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadSavedStudyAccount();
  }

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSavedStudyAccount() async {
    final creds = await ref.read(portalServiceProvider).loadStudyCredentials();
    if (!mounted) return;
    setState(() {
      _savedUsername = creds.username;
      _savedPin = creds.pin;
      _hasStudyAccount =
          creds.username != null &&
          creds.username!.isNotEmpty &&
          creds.pin != null &&
          creds.pin!.isNotEmpty;
      _isCreatingAccount = !_hasStudyAccount;
      if (_hasStudyAccount) {
        _usernameCtrl.text = creds.username!;
      }
      _isLoading = false;
    });
  }

  Future<void> _submit() async {
    final username = _usernameCtrl.text.trim();
    final pin = _pinCtrl.text.trim();

    if (pin.isEmpty) {
      setState(() => _error = 'Please enter your PIN.');
      return;
    }

    // Strict Private Portal check: ONLY 512403 or 154230 can unlock it.
    if (PortalService.isPrivatePin(pin)) {
      setState(() => _error = null);
      ref.read(isPrivateUnlockedProvider.notifier).state = true;
      await ref.read(authProvider.notifier).checkSession();
      if (!mounted) return;
      final authState = ref.read(authProvider);
      if (authState.status == AuthStatus.authenticated) {
        context.go('/home');
      } else {
        context.go('/login');
      }
      return;
    }

    if (username.isEmpty) {
      setState(() => _error = 'Please enter a username.');
      return;
    }

    if (_isCreatingAccount) {
      if (pin.length < 4) {
        setState(() => _error = 'PIN must be at least 4 digits.');
        return;
      }
      await ref.read(portalServiceProvider).saveStudyCredentials(
            username: username,
            pin: pin,
          );
      if (!mounted) return;
      ref.read(isPrivateUnlockedProvider.notifier).state = false;
      context.go('/study');
      return;
    }

    // Verify Study Material dummy portal credentials
    if (username.toLowerCase() == (_savedUsername ?? '').toLowerCase() &&
        pin == _savedPin) {
      setState(() => _error = null);
      ref.read(isPrivateUnlockedProvider.notifier).state = false;
      context.go('/study');
    } else {
      setState(() => _error = 'Invalid username or PIN.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = ref.watch(appConfigProvider).isDarkMode;

    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Study Material'),
        actions: [
          IconButton(
            tooltip: isDark ? 'Switch to Light Theme' : 'Switch to Dark Theme',
            icon: Icon(isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
            onPressed: () =>
                ref.read(appConfigProvider.notifier).setDarkMode(!isDark),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: colorScheme.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Icon(
                        Icons.menu_book_rounded,
                        size: 38,
                        color: colorScheme.primary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    _isCreatingAccount ? 'Create Study Profile' : 'Study Material Login',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _isCreatingAccount
                        ? 'Set a local username and PIN to access your study topics & tracker.'
                        : 'Enter your username and PIN to continue studying.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colorScheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 26),
                  TextField(
                    controller: _usernameCtrl,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Username',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _pinCtrl,
                    keyboardType: TextInputType.number,
                    obscureText: _obscurePin,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _submit(),
                    decoration: InputDecoration(
                      labelText: 'PIN',
                      prefixIcon: const Icon(Icons.pin_outlined),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscurePin
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () => setState(() => _obscurePin = !_obscurePin),
                      ),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: TextStyle(color: colorScheme.error, fontSize: 13),
                    ),
                  ],
                  const SizedBox(height: 22),
                  FilledButton.icon(
                    onPressed: _submit,
                    icon: const Icon(Icons.lock_open_rounded),
                    label: Text(
                      _isCreatingAccount ? 'Save & Open Study Portal' : 'Sign In',
                    ),
                  ),
                  if (_hasStudyAccount) ...[
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _isCreatingAccount = !_isCreatingAccount;
                          _error = null;
                          _pinCtrl.clear();
                        });
                      },
                      child: Text(
                        _isCreatingAccount
                            ? 'Already have a study profile? Sign In'
                            : 'Reset / Create new study profile',
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
