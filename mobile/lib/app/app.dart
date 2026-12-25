import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:private_connect/app/router.dart';
import 'package:private_connect/app/theme/app_theme.dart';
import 'package:private_connect/core/config/app_config.dart';

class PrivateConnectApp extends ConsumerWidget {
  const PrivateConnectApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final isDark = ref.watch(appConfigProvider).isDarkMode;

    return MaterialApp.router(
      title: 'Private Connect',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme(),
      darkTheme: AppTheme.darkTheme(),
      themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
      routerConfig: router,
    );
  }
}
