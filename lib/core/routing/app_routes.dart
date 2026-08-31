// ============================================================================
// lib/core/routing/app_routes.dart
//
// Defines named routes and screen generation logic.
// Simplifies stack navigation, enabling clean page routing.
// ============================================================================

import 'package:flutter/material.dart';

import 'package:bloodlink/views/auth/splash_screen.dart';

import 'package:bloodlink/views/auth/auth_gate.dart';
import 'package:bloodlink/views/auth/onboarding_screen.dart';
import 'package:bloodlink/views/auth/login_screen.dart';
import 'package:bloodlink/views/auth/register_screen.dart';
import 'package:bloodlink/views/auth/forgot_password_screen.dart';
import 'package:bloodlink/views/donor/donor_shell.dart';
import 'package:bloodlink/views/donor/request_detail_screen.dart';
import 'package:bloodlink/views/donor/edit_profile_screen.dart';
import 'package:bloodlink/views/nurse/nurse_shell.dart';
import 'package:bloodlink/views/nurse/create_request_screen.dart';
import 'package:bloodlink/views/nurse/request_manage_screen.dart';
import 'package:bloodlink/views/nurse/record_donation_screen.dart';
import 'package:bloodlink/views/nurse/add_blood_unit_screen.dart';
import 'package:bloodlink/views/admin/admin_shell.dart';
import 'package:bloodlink/views/auth/admin_login_screen.dart';
import 'package:bloodlink/views/shared/notification_screen.dart';



/// The central routing registry for BloodLink.
abstract final class AppRoutes {
  static const String splash = '/';
  static const String authGate = '/auth-gate';
  static const String onboarding = '/onboarding';
  static const String login = '/login';
  static const String register = '/register';
  static const String forgotPassword = '/forgot-password';
  
  // Admin login (web only)
  static const String adminLogin = '/admin-login';

  // Shells
  static const String donorShell = '/donor';
  static const String nurseShell = '/nurse';
  static const String adminShell = '/admin';

  // Donor Screens
  static const String requestDetail = '/donor/request-detail';
  static const String editProfile = '/donor/edit-profile';

  // Nurse Screens
  static const String createRequest = '/nurse/create-request';
  static const String requestManage = '/nurse/request-manage';
  static const String recordDonation = '/nurse/record-donation';
  static const String addBloodUnit = '/nurse/add-blood-unit';
  static const String notifications = '/notifications';

  /// Generates the routes switch.
  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    switch (settings.name) {
      case splash:
        return MaterialPageRoute(
          builder: (context) => const SplashScreen(),
          settings: settings,
        );
      case authGate:
        return MaterialPageRoute(
          builder: (context) => const AuthGate(),
          settings: settings,
        );
      case onboarding:
        return MaterialPageRoute(
          builder: (context) => const OnboardingScreen(),
          settings: settings,
        );
      case login:
        return MaterialPageRoute(
          builder: (context) => const LoginScreen(),
          settings: settings,
        );
      case register:
        return MaterialPageRoute(
          builder: (context) => const RegisterScreen(),
          settings: settings,
        );
      case forgotPassword:
        return MaterialPageRoute(
          builder: (context) => const ForgotPasswordScreen(),
          settings: settings,
        );
      case donorShell:
        return MaterialPageRoute(
          builder: (context) => const DonorShell(),
          settings: settings,
        );
      case nurseShell:
        return MaterialPageRoute(
          builder: (context) => const NurseShell(),
          settings: settings,
        );
      case adminLogin:
        return MaterialPageRoute(
          builder: (context) => const AdminLoginScreen(),
          settings: settings,
        );
      case adminShell:
        return MaterialPageRoute(
          builder: (context) => const AdminShell(),
          settings: settings,
        );
      case requestDetail:
        return MaterialPageRoute(
          builder: (context) => const RequestDetailScreen(),
          settings: settings,
        );
      case editProfile:
        return MaterialPageRoute(
          builder: (context) => const EditProfileScreen(),
          settings: settings,
        );
      case createRequest:
        return MaterialPageRoute(
          builder: (context) => const CreateRequestScreen(),
          settings: settings,
        );
      case requestManage:
        return MaterialPageRoute(
          builder: (context) => const RequestManageScreen(),
          settings: settings,
        );
      case recordDonation:
        return MaterialPageRoute(
          builder: (context) => const RecordDonationScreen(isFullScreen: true),
          settings: settings,
        );
      case addBloodUnit:
        return MaterialPageRoute(
          builder: (context) => const AddBloodUnitScreen(),
          settings: settings,
        );
      case notifications:
        return MaterialPageRoute(
          builder: (context) => const NotificationScreen(),
          settings: settings,
        );
      default:
        return MaterialPageRoute(
          builder: (context) => Scaffold(
            appBar: AppBar(title: const Text('Unknown Page')),
            body: const Center(child: Text('404: Page not found')),
          ),
        );
    }
  }
}
