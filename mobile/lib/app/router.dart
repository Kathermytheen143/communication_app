import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:private_connect/features/authentication/presentation/login_screen.dart';
import 'package:private_connect/features/authentication/presentation/onboarding_screen.dart';
import 'package:private_connect/features/authentication/presentation/register_screen.dart';
import 'package:private_connect/features/authentication/presentation/splash_screen.dart';
import 'package:private_connect/features/connections/presentation/find_people_screen.dart';
import 'package:private_connect/features/home/presentation/home_screen.dart';
import 'package:private_connect/features/portal/portal_gate_screen.dart';
import 'package:private_connect/features/portal/portal_provider.dart';
import 'package:private_connect/features/profile/presentation/profile_screen.dart';
import 'package:private_connect/features/profile/presentation/settings_screen.dart';
import 'package:private_connect/features/rooms/presentation/create_room_screen.dart';
import 'package:private_connect/features/rooms/presentation/join_room_screen.dart';
import 'package:private_connect/features/rooms/presentation/room_shell_screen.dart';
import 'package:private_connect/features/study/study_portal_screen.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/',
    redirect: (context, state) {
      final path = state.matchedLocation;
      final isPublicRoute = path == '/' || path == '/portal-gate' || path == '/study';
      final isPrivateUnlocked = ref.read(isPrivateUnlockedProvider);

      if (!isPublicRoute && !isPrivateUnlocked) {
        return '/portal-gate';
      }
      return null;
    },
    routes: [
      GoRoute(path: '/', builder: (context, state) => const SplashScreen()),
      GoRoute(path: '/portal-gate', builder: (context, state) => const PortalGateScreen()),
      GoRoute(path: '/study', builder: (context, state) => const StudyPortalScreen()),
      GoRoute(path: '/onboarding', builder: (context, state) => const OnboardingScreen()),
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(path: '/register', builder: (context, state) => const RegisterScreen()),
      GoRoute(path: '/home', builder: (context, state) => const HomeScreen()),
      GoRoute(path: '/people/search', builder: (context, state) => const FindPeopleScreen()),
      GoRoute(path: '/rooms/create', builder: (context, state) => const CreateRoomScreen()),
      GoRoute(path: '/rooms/join', builder: (context, state) => const JoinRoomScreen()),
      GoRoute(
        path: '/rooms/:roomId',
        builder: (context, state) {
          final tabParam = int.tryParse(state.uri.queryParameters['tab'] ?? '0') ?? 0;
          final autoAction = state.uri.queryParameters['auto'];
          return RoomShellScreen(
            roomId: state.pathParameters['roomId']!,
            initialTab: tabParam,
            autoCallAction: autoAction,
          );
        },
      ),
      GoRoute(path: '/profile', builder: (context, state) => const ProfileScreen()),
      GoRoute(path: '/settings', builder: (context, state) => const SettingsScreen()),
    ],
  );
});
