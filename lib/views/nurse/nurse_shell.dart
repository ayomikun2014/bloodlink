import 'package:bloodlink/widgets/app_scaffold.dart';
// ============================================================================
// lib/views/nurse/nurse_shell.dart
//
// Root navigation layout wrapper for the Nurse/Staff portal.
// Syncs global inventory stock and request streams on load.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/providers/inventory_provider.dart';
import 'package:bloodlink/providers/request_provider.dart';
import 'package:bloodlink/providers/analytics_provider.dart';
import 'package:bloodlink/providers/notification_provider.dart';
import 'package:bloodlink/providers/auth_provider.dart';
import 'package:bloodlink/views/nurse/nurse_home_screen.dart';
import 'package:bloodlink/views/nurse/nurse_inventory_screen.dart';
import 'package:bloodlink/views/nurse/nurse_requests_screen.dart';

import 'package:bloodlink/views/nurse/staff_profile_screen.dart';

/// Bottom navigation shell wrapping all nurse portal views.
class NurseShell extends StatefulWidget {
  const NurseShell({super.key});

  @override
  State<NurseShell> createState() => _NurseShellState();
}

class _NurseShellState extends State<NurseShell> {
  int _selectedIndex = 0;

  List<Widget> get _pages => [
    const NurseHomeScreen(),
    const NurseRequestsScreen(),
    const NurseInventoryScreen(),
    const StaffProfileScreen(),
  ];

  @override
  void initState() {
    super.initState();
    // Start global stream listeners for hospital open requests and stock levels
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<RequestProvider>().startOpenRequestsStream();
      context.read<InventoryProvider>().startStockStream();
      context.read<AnalyticsProvider>().loadDashboard();

      final staff = context.read<AuthProvider>().currentUser;
      if (staff.uid.isNotEmpty) {
        context.read<NotificationProvider>().startListening(staff.uid);
      }
    });
  }

  RequestProvider? _requestProvider;
  InventoryProvider? _inventoryProvider;
  NotificationProvider? _notificationProvider;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _requestProvider = context.read<RequestProvider>();
    _inventoryProvider = context.read<InventoryProvider>();
    _notificationProvider = context.read<NotificationProvider>();
  }

  @override
  void dispose() {
    _requestProvider?.stopListening();
    _inventoryProvider?.stopListening();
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final requests = context.watch<RequestProvider>().openRequests;

    // Total pending donor responses across all open requests
    final totalResponders = requests
        .where(
          (r) =>
              r.status == RequestStatus.pending ||
              r.status == RequestStatus.matched,
        )
        .fold<int>(0, (sum, r) => sum + r.pendingResponderCount);

    return AppScaffold(
      body: IndexedStack(
        index: _selectedIndex.clamp(0, _pages.length - 1),
        children: _pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: _onItemTapped,
        indicatorColor: isDark
            ? AppColors.darkPrimary.withValues(alpha: 0.2)
            : AppColors.primary.withValues(alpha: 0.1),
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard, color: AppColors.primary),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: totalResponders > 0,
              label: Text(
                totalResponders > 9 ? '9+' : '$totalResponders',
                style: const TextStyle(fontSize: 10, color: Colors.white),
              ),
              backgroundColor: AppColors.primary,
              child: const Icon(Icons.format_list_bulleted_outlined),
            ),
            selectedIcon: Badge(
              isLabelVisible: totalResponders > 0,
              label: Text(
                totalResponders > 9 ? '9+' : '$totalResponders',
                style: const TextStyle(fontSize: 10, color: Colors.white),
              ),
              backgroundColor: AppColors.primary,
              child: const Icon(
                Icons.format_list_bulleted,
                color: AppColors.primary,
              ),
            ),
            label: 'Requests',
          ),
          const NavigationDestination(
            icon: Icon(Icons.kitchen_outlined),
            selectedIcon: Icon(Icons.kitchen, color: AppColors.primary),
            label: 'Inventory',
          ),
          const NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person, color: AppColors.primary),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
