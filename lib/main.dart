// ============================================================================
// lib/main.dart
//
// The root widget of BloodLink. Initialises Supabase (the backend) and Firebase
// Cloud Messaging (push delivery only), sets up the multi-provider dependency
// injection hierarchy, theme options, and routes the navigation flow.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:bloodlink/core/constants/supabase_config.dart';
import 'package:bloodlink/firebase_options.dart';
import 'package:provider/provider.dart';

// Services
import 'package:bloodlink/services/eligibility_service.dart';
import 'package:bloodlink/services/location_service.dart';
import 'package:bloodlink/services/matching_service.dart';
import 'package:bloodlink/services/auth_service.dart';
import 'package:bloodlink/services/user_service.dart';
import 'package:bloodlink/services/donor_service.dart';
import 'package:bloodlink/services/inventory_service.dart';
import 'package:bloodlink/services/request_service.dart';
import 'package:bloodlink/services/donation_service.dart';
import 'package:bloodlink/services/notification_service.dart';
import 'package:bloodlink/services/analytics_service.dart';
import 'package:bloodlink/services/access_code_service.dart';

// Providers & Themes
import 'package:bloodlink/core/theme/app_theme.dart';
import 'package:bloodlink/core/routing/app_routes.dart';
import 'package:bloodlink/providers/auth_provider.dart';
import 'package:bloodlink/providers/user_provider.dart';
import 'package:bloodlink/providers/donor_provider.dart';
import 'package:bloodlink/providers/inventory_provider.dart';
import 'package:bloodlink/providers/request_provider.dart';
import 'package:bloodlink/providers/donation_provider.dart';
import 'package:bloodlink/providers/matching_provider.dart';
import 'package:bloodlink/providers/notification_provider.dart';
import 'package:bloodlink/providers/analytics_provider.dart';
import 'package:bloodlink/providers/access_code_provider.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // an unrelated screen.
  await Supabase.initialize(
    url: SupabaseConfig.url,
    publishableKey: SupabaseConfig.publishableKey,
  );

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    debugPrint('Firebase (messaging) initialisation error: $e');
  }

  // Instantiating services
  final eligibilityService = EligibilityService();
  final locationService = LocationService();
  final matchingService = MatchingService(locationService);

  final authService = AuthService();
  final userService = UserService();
  final donorService = DonorService(eligibilityService);
  final inventoryService = InventoryService();
  final requestService = RequestService();
  final donationService = DonationService(eligibilityService);
  final notificationService = NotificationService(authService);
  final analyticsService = AnalyticsService(inventoryService);
  final accessCodeService = AccessCodeService();

  runApp(
    MultiProvider(
      providers: [
        // Theme selection settings provider
        ChangeNotifierProvider(create: (_) => ThemeProvider()),

        // Core business logic providers
        ChangeNotifierProvider(
          create: (_) => AuthProvider(
            authService,
            eligibilityService,
            notificationService,
          ),
        ),
        ChangeNotifierProvider(
          create: (_) => UserProvider(userService, notificationService),
        ),
        ChangeNotifierProvider(
          create: (_) =>
              DonorProvider(donorService, userService, eligibilityService),
        ),
        ChangeNotifierProvider(
          create: (_) => InventoryProvider(inventoryService),
        ),
        ChangeNotifierProvider(
          create: (_) => RequestProvider(requestService, notificationService),
        ),
        ChangeNotifierProvider(
          create: (_) => DonationProvider(donationService),
        ),
        ChangeNotifierProvider(
          create: (_) => MatchingProvider(
            donorService,
            matchingService,
            locationService,
            notificationService,
          ),
        ),
        ChangeNotifierProvider(
          create: (_) => NotificationProvider(notificationService),
        ),
        ChangeNotifierProvider(
          create: (_) => AnalyticsProvider(analyticsService),
        ),
        ChangeNotifierProvider(
          create: (_) => AccessCodeProvider(accessCodeService),
        ),
      ],
      child: const BloodLinkApp(),
    ),
  );
}

class BloodLinkApp extends StatelessWidget {
  const BloodLinkApp({super.key});

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();

    return MaterialApp(
      title: 'BloodLink',
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeProvider.themeMode,
      debugShowCheckedModeBanner: false,
      initialRoute: kIsWeb ? AppRoutes.adminLogin : AppRoutes.splash,
      onGenerateRoute: AppRoutes.onGenerateRoute,
    );
  }
}
