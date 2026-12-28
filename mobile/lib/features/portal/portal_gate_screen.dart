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
  final _pinCtrl = TextEditingController();
  bool _hasStudyPin = false;
  bool _isSettingPin = false;
  bool _isLoading = true;
  bool _obscurePin = true;
  String? _savedPin;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadSavedStudyPin();
  }

  @override
  void dispose() {
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSavedStudyPin() async {
    final creds = await ref.read(portalServiceProvider).loadStudyCredentials();
    if (!mounted) return;
    setState(() {
      _savedPin = creds.pin;
      _hasStudyPin = creds.pin != null && creds.pin!.isNotEmpty;
      _isSettingPin = !_hasStudyPin;
      _isLoading = false;
    });
  }

  Future<void> _submit() async {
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

    if (_isSettingPin) {
      if (pin.length < 4) {
        setState(() => _error = 'PIN must be at least 4 digits.');
        return;
      }
      await ref.read(portalServiceProvider).saveStudyCredentials(
            username: 'student',
            pin: pin,
          );
      if (!mounted) return;
      ref.read(isPrivateUnlockedProvider.notifier).state = false;
      context.go('/study');
      return;
    }

    if (pin == _savedPin) {
      setState(() => _error = null);
      ref.read(isPrivateUnlockedProvider.notifier).state = false;
      context.go('/study');
    } else {
      setState(() => _error = 'Invalid PIN.');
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
                    _isSettingPin ? 'Set Study PIN' : 'Enter PIN',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _isSettingPin
                        ? 'Create a PIN to access your study topics & tracker.'
                        : 'Enter your PIN to open Study Material.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colorScheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 26),
                  TextField(
                    controller: _pinCtrl,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    obscureText: _obscurePin,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 22,
                      letterSpacing: 6,
                      fontWeight: FontWeight.w700,
                    ),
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
                      textAlign: TextAlign.center,
                      style: TextStyle(color: colorScheme.error, fontSize: 13),
                    ),
                  ],
                  const SizedBox(height: 22),
                  FilledButton.icon(
                    onPressed: _submit,
                    icon: const Icon(Icons.lock_open_rounded),
                    label: Text(
                      _isSettingPin ? 'Save PIN & Open' : 'Unlock',
                    ),
                  ),
                  if (_hasStudyPin) ...[
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _isSettingPin = !_isSettingPin;
                          _error = null;
                          _pinCtrl.clear();
                        });
                      },
                      child: Text(
                        _isSettingPin
                            ? 'Already have a PIN? Unlock'
                            : 'Reset Study PIN',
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
