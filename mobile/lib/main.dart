import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:private_connect/app/app.dart';
import 'package:private_connect/core/config/app_config.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final initialConfig = await AppConfig.load();

  runApp(
    ProviderScope(
      overrides: [
        appConfigProvider.overrideWith((ref) => AppConfigNotifier(initialConfig)),
      ],
      child: const PrivateConnectApp(),
    ),
  );
}
