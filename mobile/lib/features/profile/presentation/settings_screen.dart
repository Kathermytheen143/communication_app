import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:private_connect/core/config/app_config.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late final TextEditingController _serverController;
  bool _testing = false;
  String? _testResult;

  @override
  void initState() {
    super.initState();
    _serverController = TextEditingController(
      text: ref.read(appConfigProvider).apiBaseUrl,
    );
  }

  @override
  void dispose() {
    _serverController.dispose();
    super.dispose();
  }

  Future<void> _saveAndTest() async {
    final url = _serverController.text.trim();
    if (url.isEmpty || (!url.startsWith('http://') && !url.startsWith('https://'))) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid http:// or https:// URL')),
      );
      return;
    }

    await ref.read(appConfigProvider.notifier).setServerUrl(url);
    setState(() {
      _testing = true;
      _testResult = null;
    });

    try {
      final resp = await Dio(
        BaseOptions(connectTimeout: const Duration(seconds: 6)),
      ).get('$url/health');
      if (resp.statusCode == 200) {
        setState(() => _testResult = 'Connected to server successfully.');
      } else {
        setState(() => _testResult = 'Server responded with status ${resp.statusCode}.');
      }
    } catch (e) {
      setState(() => _testResult = 'Connection failed: $e');
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(appConfigProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Cloud or Self-Hosted Server',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            'Enter your Cloud VPS URL to use the app from anywhere (e.g. https://api.yourdomain.com or http://YOUR_VPS_IP:8000), or your local Wi-Fi IP for LAN testing.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _serverController,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'Backend API Base URL',
              prefixIcon: Icon(Icons.dns_outlined),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _testing ? null : _saveAndTest,
            icon: _testing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check_circle_outline),
            label: const Text('Save & Test Connection'),
          ),
          if (_testResult != null) ...[
            const SizedBox(height: 10),
            Text(
              _testResult!,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 28),
          Text(
            'Appearance',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 8),
          Card(
            child: SwitchListTile(
              title: const Text('Dark Theme'),
              subtitle: const Text('Use premium dark appearance'),
              value: config.isDarkMode,
              onChanged: (v) => ref.read(appConfigProvider.notifier).setDarkMode(v),
            ),
          ),
        ],
      ),
    );
  }
}
