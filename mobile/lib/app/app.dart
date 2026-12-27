import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:private_connect/app/router.dart';
import 'package:private_connect/app/theme/app_theme.dart';
import 'package:private_connect/core/config/app_config.dart';
import 'package:private_connect/features/portal/portal_provider.dart';

class PrivateConnectApp extends ConsumerWidget {
  const PrivateConnectApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final isDark = ref.watch(appConfigProvider).isDarkMode;
    final isPrivateUnlocked = ref.watch(isPrivateUnlockedProvider);

    return MaterialApp.router(
      title: 'Study Material',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme(),
      darkTheme: isPrivateUnlocked ? AppTheme.privatePortalTheme() : AppTheme.darkTheme(),
      themeMode: isPrivateUnlocked
          ? ThemeMode.dark
          : (isDark ? ThemeMode.dark : ThemeMode.light),
      routerConfig: router,
    );
  }
}
