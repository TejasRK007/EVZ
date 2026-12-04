import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:terron/features/splash/splash_screen.dart';
import 'package:terron/features/auth/login_screen.dart';
import 'package:terron/features/auth/register_screen.dart';
import 'package:terron/features/auth/forgot_password_screen.dart';
import 'package:terron/features/dashboard/main_shell.dart';
import 'package:terron/features/dashboard/dashboard_screen.dart';
import 'package:terron/features/farm_registration/farm_registration_screen.dart';
import 'package:terron/features/farm_registration/farm_detail_screen.dart';
import 'package:terron/features/gps_mapping/gps_mapping_screen.dart';
import 'package:terron/features/verification/verification_screen.dart';
import 'package:terron/features/carbon_calculator/carbon_calculator_screen.dart';
import 'package:terron/features/carbon_footprint/farm_carbon_footprint_screen.dart';
import 'package:terron/features/deforestation_risk/deforestation_risk_screen.dart';
import 'package:terron/features/supply_chain/supply_chain_screen.dart';
import 'package:terron/features/dossier/dossier_screen.dart';
import 'package:terron/features/profile/profile_screen.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();
final _shellNavigatorKey = GlobalKey<NavigatorState>();

class TerronRouter {
  static final GoRouter router = GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/splash',
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/register',
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (context, state) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: '/farm-detail/:id',
        builder: (context, state) {
          final farmId = state.pathParameters['id'] ?? '';
          return FarmDetailScreen(farmId: farmId);
        },
      ),
      GoRoute(
        path: '/supply-chain',
        builder: (context, state) => const SupplyChainScreen(),
      ),
      GoRoute(
        path: '/dossier',
        builder: (context, state) {
          final farmId = state.uri.queryParameters['farmId'];
          return DossierScreen(initialFarmId: farmId);
        },
      ),
      GoRoute(
        path: '/deforestation-risk',
        builder: (context, state) {
          final farmId = state.uri.queryParameters['farmId'];
          return DeforestationRiskScreen(initialFarmId: farmId);
        },
      ),
      GoRoute(
        path: '/carbon-footprint',
        builder: (context, state) {
          final farmId = state.uri.queryParameters['farmId'];
          return FarmCarbonFootprintScreen(initialFarmId: farmId);
        },
      ),
      ShellRoute(
        navigatorKey: _shellNavigatorKey,
        builder: (context, state, child) => MainShell(child: child),
        routes: [
          GoRoute(
            path: '/dashboard',
            builder: (context, state) => const DashboardScreen(),
          ),
          GoRoute(
            path: '/farm-registration',
            builder: (context, state) => const FarmRegistrationScreen(),
          ),
          GoRoute(
            path: '/gps-mapping',
            builder: (context, state) {
              final farmId = state.uri.queryParameters['farmId'];
              return GpsMappingScreen(initialFarmId: farmId);
            },
          ),
          GoRoute(
            path: '/verification',
            builder: (context, state) => const VerificationScreen(),
          ),
          GoRoute(
            path: '/carbon-calculator',
            builder: (context, state) => const CarbonCalculatorScreen(),
          ),
          GoRoute(
            path: '/profile',
            builder: (context, state) => const ProfileScreen(),
          ),
        ],
      ),
    ],
  );
}
