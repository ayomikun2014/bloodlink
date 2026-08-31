import 'package:bloodlink/widgets/app_scaffold.dart';
// ============================================================================
// lib/views/donor/donor_shell.dart
//
// Root mobile navigation wrapper for the Donor portal.
// Exposes bottom navigation, state setup listeners, and routes sub-pages.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/providers/auth_provider.dart';
import 'package:bloodlink/providers/donation_provider.dart';
import 'package:bloodlink/providers/donor_provider.dart';
import 'package:bloodlink/providers/notification_provider.dart';
import 'package:bloodlink/providers/request_provider.dart';
import 'package:bloodlink/views/donor/donor_history_screen.dart';
import 'package:bloodlink/views/donor/donor_home_screen.dart';
import 'package:bloodlink/views/donor/donor_profile_screen.dart';
import 'package:bloodlink/views/donor/donor_requests_screen.dart';
import 'package:bloodlink/widgets/app_loader.dart';

/// Navigation shell wrapping all sub-dashboards for the Donor portal.
class DonorShell extends StatefulWidget {
  const DonorShell({super.key});

  @override
  State<DonorShell> createState() => _DonorShellState();
}


class _DonorShellState extends State<DonorShell> {
  int _selectedIndex = 0;

  final List<Widget> _pages = [
    const DonorHomeScreen(),
    const DonorRequestsScreen(),
    const DonorHistoryScreen(),
    const DonorProfileScreen(),
  ];

  @override
  void initState() {
    super.initState();
    // Start real-time Firestore listeners for the authenticated donor
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final user = context.read<AuthProvider>().currentUser;
      if (user.isNotEmpty) {
        context.read<DonorProvider>().startListening(user.uid);
        context.read<RequestProvider>().startDonorRequestsStream(user.bloodGroup);
        context.read<DonationProvider>().startDonorHistoryStream(user.uid);
        context.read<NotificationProvider>().startListening(user.uid);
      }
    });
  }

  DonorProvider? _donorProvider;
  RequestProvider? _requestProvider;
  DonationProvider? _donationProvider;
  NotificationProvider? _notificationProvider;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _donorProvider = context.read<DonorProvider>();
    _requestProvider = context.read<RequestProvider>();
    _donationProvider = context.read<DonationProvider>();
    _notificationProvider = context.read<NotificationProvider>();
  }

  @override
  void dispose() {
    _donorProvider?.stopListening();
    _requestProvider?.stopListening();
    _donationProvider?.stopListening();
    _notificationProvider?.stopListening();
    super.dispose();
  }

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    final donorProvider = context.watch<DonorProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Show initial loading block if donor details haven't synced yet
    if (donorProvider.donor == null && donorProvider.isLoading) {
      return AppScaffold(
        body: const AppLoader(message: 'Syncing donor profile details...'),
      );
    }

    return AppScaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: _pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: _onItemTapped,
        indicatorColor: isDark 
            ? AppColors.darkPrimary.withValues(alpha: 0.2) 
            : AppColors.primary.withValues(alpha: 0.1),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home, color: AppColors.primary),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.local_hospital_outlined),
            selectedIcon: Icon(Icons.local_hospital, color: AppColors.primary),
            label: 'Requests',
          ),
          NavigationDestination(
            icon: Icon(Icons.history_toggle_off_outlined),
            selectedIcon: Icon(Icons.history, color: AppColors.primary),
            label: 'History',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person, color: AppColors.primary),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
