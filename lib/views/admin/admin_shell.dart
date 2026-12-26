// ============================================================================
// lib/views/admin/admin_shell.dart
//
// Responsive shell layout for the Admin web control panel.
// Integrates NavigationRail on desktop viewports and Drawers on mobile/tablet views.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:bloodlink/core/responsive/responsive.dart';
import 'package:bloodlink/core/routing/app_routes.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_typography.dart';
import 'package:bloodlink/core/theme/app_theme.dart';
import 'package:bloodlink/models/user_model.dart';
import 'package:bloodlink/providers/analytics_provider.dart';
import 'package:bloodlink/providers/auth_provider.dart';
import 'package:bloodlink/providers/user_provider.dart';
import 'package:bloodlink/providers/notification_provider.dart';
import 'package:bloodlink/views/admin/admin_dashboard_screen.dart';
import 'package:bloodlink/views/admin/admin_donors_screen.dart';
import 'package:bloodlink/views/admin/admin_inventory_screen.dart';
import 'package:bloodlink/views/admin/admin_requests_screen.dart';
import 'package:bloodlink/views/admin/admin_staff_screen.dart';
import 'package:bloodlink/views/admin/admin_profile_screen.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/views/shared/notification_screen.dart';
import 'package:bloodlink/models/notification_model.dart';
import 'package:intl/intl.dart';
import 'package:bloodlink/widgets/app_dialogs.dart';

/// Responsive shell mapping all admin portals.
class AdminShell extends StatefulWidget {
  const AdminShell({super.key});

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  int _selectedIndex = 0;

  List<Widget> get _pages => [
    const AdminDashboardScreen(),
    const AdminDonorsScreen(),
    const AdminInventoryScreen(),
    const AdminRequestsScreen(),
    const AdminStaffScreen(),
    const NotificationScreen(isEmbedded: true),
    const AdminProfileScreen(),
  ];

  int get _clampedIndex => _selectedIndex.clamp(0, _pages.length - 1);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<UserProvider>().startAllUsersStream();
      final admin = context.read<AuthProvider>().currentUser;
      if (admin.uid.isNotEmpty) {
        context.read<NotificationProvider>().startListening(admin.uid);
      }
      final ap = context.read<AnalyticsProvider>();
      ap.loadDashboard();
      ap.loadDemandForecast();
    });
  }

  NotificationProvider? _notificationProvider;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _notificationProvider = context.read<NotificationProvider>();
  }

  @override
  void dispose() {
    _notificationProvider?.stopListening();
    super.dispose();
  }

  Future<void> _logout(BuildContext context) async {
    final confirmed = await AppDialogs.confirm(
      context,
      title: 'Log Out',
      message: 'Are you sure you want to log out of the admin panel?',
      confirmLabel: 'Log Out',
    );

    if (confirmed == true && context.mounted) {
      await context.read<AuthProvider>().logout();
      if (context.mounted) {
        Navigator.of(
          context,
        ).pushNamedAndRemoveUntil(AppRoutes.authGate, (route) => false);
      }
    }
  }

  /// Handles the browser/system back gesture.
  void _handleBack(BuildContext context) {
    if (_selectedIndex != 0) {
      setState(() => _selectedIndex = 0);
    } else {
      _logout(context);
    }
  }

  Widget _buildProfileMenu(
    BuildContext context,
    bool isDark,
    UserModel admin,
    int unreadCount,
  ) {
    return Theme(
      data: Theme.of(
        context,
      ).copyWith(cardColor: isDark ? const Color(0xFF0C1D18) : Colors.white),
      child: PopupMenuButton<int>(
        offset: const Offset(0, 50),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: isDark ? const Color(0xFF142E29) : AppColors.outline,
          ),
        ),
        onSelected: (value) async {
          if (value == 1) {
            setState(() => _selectedIndex = 6); // Navigate to Profile
          } else if (value == 2) {
            // Profile page also doubles as Admin Settings
            setState(() => _selectedIndex = 6);
          } else if (value == 3) {
            setState(
              () => _selectedIndex = 5,
            ); // Navigate inline to Notification Center
          } else if (value == 4) {
            await _logout(context);
          }
        },
        itemBuilder: (context) => [
          PopupMenuItem<int>(
            enabled: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    admin.fullName.isNotEmpty ? admin.fullName : 'Admin Panel',
                    style: AppTypography.bodyLg.copyWith(
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : AppColors.textPrimary,
                    ),
                  ),
                  AppSpacing.gapXxs,
                  Text(
                    admin.email,
                    style: AppTypography.caption.copyWith(
                      color: isDark
                          ? const Color(0xFF2EC4B6)
                          : AppColors.textSecondary,
                    ),
                  ),
                  AppSpacing.gapSm,
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF143029)
                              : AppColors.primarySurface,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'ADMINISTRATOR',
                          style: AppTypography.caption.copyWith(
                            color: isDark
                                ? const Color(0xFF2EC4B6)
                                : AppColors.primary,
                            fontWeight: FontWeight.bold,
                            fontSize: 9,
                          ),
                        ),
                      ),
                      AppSpacing.gapXs,
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF14202B)
                              : AppColors.infoSurface,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'Full Access',
                          style: AppTypography.caption.copyWith(
                            color: isDark ? AppColors.info : AppColors.info,
                            fontWeight: FontWeight.bold,
                            fontSize: 9,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const PopupMenuDivider(),
          PopupMenuItem<int>(
            value: 1,
            child: Row(
              children: [
                Icon(
                  Icons.person_outline_rounded,
                  size: 18,
                  color: isDark
                      ? AppColors.darkTextSecondary
                      : AppColors.textSecondary,
                ),
                AppSpacing.gapMd,
                const Text('My Profile'),
              ],
            ),
          ),
          PopupMenuItem<int>(
            value: 2,
            child: Row(
              children: [
                Icon(
                  Icons.settings_outlined,
                  size: 18,
                  color: isDark
                      ? AppColors.darkTextSecondary
                      : AppColors.textSecondary,
                ),
                AppSpacing.gapMd,
                const Text('Settings'),
              ],
            ),
          ),
          PopupMenuItem<int>(
            value: 3,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.notifications_none_outlined,
                      size: 18,
                      color: isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.textSecondary,
                    ),
                    AppSpacing.gapMd,
                    const Text('Notification Hub'),
                  ],
                ),
                if (unreadCount > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$unreadCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const PopupMenuDivider(),
          PopupMenuItem<int>(
            value: 4,
            child: Row(
              children: [
                const Icon(
                  Icons.logout_rounded,
                  size: 18,
                  color: AppColors.danger,
                ),
                AppSpacing.gapMd,
                Text(
                  'Log Out',
                  style: AppTypography.bodyMd.copyWith(
                    color: AppColors.danger,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          margin: const EdgeInsets.only(right: AppSpacing.sm),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(30),
            border: Border.all(
              color: isDark ? const Color(0xFF142E29) : AppColors.outline,
              width: 1.5,
            ),
            color: isDark ? const Color(0xFF091613) : Colors.transparent,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 12,
                backgroundColor: isDark
                    ? const Color(0xFF2EC4B6)
                    : AppColors.primary,
                child: const Text(
                  'A',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              AppSpacing.gapSm,
              Text(
                'Admin Panel',
                style: AppTypography.bodyMd.copyWith(
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : AppColors.textPrimary,
                ),
              ),
              AppSpacing.gapXs,
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 16,
                color: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNotificationMenu(
    BuildContext context,
    bool isDark,
    int unreadCount,
    List<NotificationModel> notifications,
  ) {
    final recentNotifs = notifications.take(3).toList();

    return Theme(
      data: Theme.of(
        context,
      ).copyWith(cardColor: isDark ? const Color(0xFF0C1D18) : Colors.white),
      child: PopupMenuButton<int>(
        offset: const Offset(0, 50),
        constraints: const BoxConstraints(minWidth: 380, maxWidth: 380),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: isDark ? const Color(0xFF142E29) : AppColors.outline,
          ),
        ),
        onSelected: (value) {
          if (value == 999) {
            // "View All Notifications"
            setState(
              () => _selectedIndex = 5,
            ); // Navigate to inline Notification screen (index 5)
          } else if (value >= 0 && value < recentNotifs.length) {
            // Opened a specific notification
            final item = recentNotifs[value];
            // Mark as read
            context.read<NotificationProvider>().markAsRead(item.id);
            // Open details dialog
            _openNotificationDetail(context, item);
          }
        },
        itemBuilder: (context) => [
          // Header
          PopupMenuItem<int>(
            enabled: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Live Notifications',
                    style: AppTypography.bodyLg.copyWith(
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : AppColors.textPrimary,
                    ),
                  ),
                  if (unreadCount > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(
                          0xFFF7B500,
                        ), // Yellow/amber color matching the screenshot
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '$unreadCount New',
                        style: const TextStyle(
                          color: Colors.black,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const PopupMenuDivider(),

          if (recentNotifs.isEmpty)
            PopupMenuItem<int>(
              enabled: false,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 24.0),
                alignment: Alignment.center,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.notifications_off_outlined,
                      size: 28,
                      color: isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.textSecondary,
                    ),
                    AppSpacing.gapSm,
                    Text(
                      'No notifications yet',
                      style: AppTypography.bodySm.copyWith(
                        color: isDark
                            ? AppColors.darkTextSecondary
                            : AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            ...List.generate(recentNotifs.length, (index) {
              final item = recentNotifs[index];
              final emoji = _getEmojiForType(item.type);

              return PopupMenuItem<int>(
                value: index,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 4.0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Circular Emoji avatar container
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF142E29)
                              : AppColors.primarySurface,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          emoji,
                          style: const TextStyle(fontSize: 16),
                        ),
                      ),
                      AppSpacing.gapMd,
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    item.title,
                                    style: AppTypography.bodySm.copyWith(
                                      fontWeight: item.isRead
                                          ? FontWeight.normal
                                          : FontWeight.bold,
                                      color: isDark
                                          ? Colors.white
                                          : AppColors.textPrimary,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (!item.isRead)
                                  Container(
                                    width: 6,
                                    height: 6,
                                    decoration: const BoxDecoration(
                                      color: AppColors.primary,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                              ],
                            ),
                            AppSpacing.gapXxs,
                            Text(
                              item.body,
                              style: AppTypography.caption.copyWith(
                                color: isDark
                                    ? AppColors.darkTextSecondary
                                    : AppColors.textSecondary,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            AppSpacing.gapXxs,
                            Text(
                              item.timeAgo,
                              style: AppTypography.caption.copyWith(
                                fontSize: 9,
                                color: isDark
                                    ? AppColors.darkTextSecondary.withValues(
                                        alpha: 0.6,
                                      )
                                    : AppColors.textSecondary.withValues(
                                        alpha: 0.6,
                                      ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),

          const PopupMenuDivider(),
          // View all footer
          PopupMenuItem<int>(
            value: 999,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 4.0),
              alignment: Alignment.center,
              child: Text(
                'View All Notifications',
                style: AppTypography.bodySm.copyWith(
                  color: isDark ? const Color(0xFF2EC4B6) : AppColors.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
        child: Stack(
          alignment: Alignment.center,
          children: [
            IconButton(
              icon: Icon(
                Icons.notifications_none_outlined,
                color: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.textSecondary,
              ),
              onPressed:
                  null, // Disabled so clicking on Stack/child triggers PopupMenuButton
            ),
            if (unreadCount > 0)
              Positioned(
                right: 6,
                top: 6,
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                  ),
                  constraints: const BoxConstraints(
                    minWidth: 14,
                    minHeight: 14,
                  ),
                  child: Text(
                    unreadCount > 99 ? '99+' : '$unreadCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 8,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _getEmojiForType(NotificationType type) {
    switch (type) {
      case NotificationType.request:
        return '🩸';
      case NotificationType.eligibility:
        return '🏆';
      case NotificationType.system:
        return '📢';
      case NotificationType.reminder:
        return '⏰';
    }
  }

  void _openNotificationDetail(BuildContext context, NotificationModel item) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
          ),
          title: Text(
            item.title,
            style: AppTypography.headingSm.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.body,
                style: AppTypography.bodyMd.copyWith(
                  color: isDark
                      ? AppColors.darkTextPrimary
                      : AppColors.textPrimary,
                ),
              ),
              AppSpacing.gapLg,
              Row(
                children: [
                  Icon(
                    Icons.access_time,
                    size: 14.0,
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.textSecondary,
                  ),
                  AppSpacing.gapXs,
                  Text(
                    DateFormat('yyyy-MM-dd  HH:mm').format(item.createdAt),
                    style: AppTypography.caption.copyWith(
                      color: isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  Widget _buildDrawerContent(
    BuildContext context,
    bool isDark,
    bool isDesktop,
    List<NavigationRailDestination> navigationItems,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DrawerHeader(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF091613) : AppColors.primarySurface,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Image.asset(
                'assets/images/logo.png',
                width: 36.0,
                height: 36.0,
                fit: BoxFit.contain,
              ),
              AppSpacing.gapSm,
              Text(
                'BloodLink Admin',
                style: AppTypography.headingSm.copyWith(
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
        ...List.generate(navigationItems.length, (index) {
          final dest = navigationItems[index];
          return ListTile(
            leading: _selectedIndex == index ? dest.selectedIcon : dest.icon,
            title: dest.label,
            selected: _selectedIndex == index,
            selectedTileColor: isDark
                ? const Color(0xFF143029)
                : AppColors.primary.withValues(alpha: 0.08),
            selectedColor: isDark ? const Color(0xFF2EC4B6) : AppColors.primary,
            onTap: () {
              setState(() => _selectedIndex = index);
              if (!isDesktop) {
                Navigator.of(context).pop(); // Close drawer on mobile
              }
            },
          );
        }),
        const Spacer(),
        const Divider(),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          child: _LogoutButton(onTap: () => _logout(context)),
        ),
        AppSpacing.gapMd,
        const Divider(height: 1),
        const Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.md,
          ),
          child: _AdminFooterCredits(),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final themeProvider = context.watch<ThemeProvider>();
    final authProvider = context.watch<AuthProvider>();
    final notifProvider = context.watch<NotificationProvider>();
    final admin = authProvider.currentUser;
    final unreadCount = notifProvider.unreadCount;

    final topBarBgColor = isDark ? const Color(0xFF071412) : Colors.white;
    final topBarBorderColor = isDark
        ? const Color(0xFF142E29)
        : AppColors.outline;

    final navigationItems = [
      const NavigationRailDestination(
        icon: Icon(Icons.dashboard_outlined),
        selectedIcon: Icon(Icons.dashboard),
        label: Text('Overview'),
      ),
      const NavigationRailDestination(
        icon: Icon(Icons.people_outline),
        selectedIcon: Icon(Icons.people),
        label: Text('Donors'),
      ),
      const NavigationRailDestination(
        icon: Icon(Icons.kitchen_outlined),
        selectedIcon: Icon(Icons.kitchen),
        label: Text('Inventory'),
      ),
      const NavigationRailDestination(
        icon: Icon(Icons.format_list_bulleted_outlined),
        selectedIcon: Icon(Icons.format_list_bulleted),
        label: Text('Requests'),
      ),
      const NavigationRailDestination(
        icon: Icon(Icons.badge_outlined),
        selectedIcon: Icon(Icons.badge),
        label: Text('Staff'),
      ),
      const NavigationRailDestination(
        icon: Icon(Icons.notifications_none_outlined),
        selectedIcon: Icon(Icons.notifications),
        label: Text('Notifications'),
      ),
    ];

    final width = MediaQuery.of(context).size.width;
    final isLargeDesktop = width >= 1100;
    final isMobileView = width < 750;

    final leadingWidget = Builder(
      builder: (context) {
        return isMobileView
            ? IconButton(
                icon: Icon(
                  Icons.menu,
                  color: isDark
                      ? AppColors.darkTextPrimary
                      : AppColors.textPrimary,
                ),
                onPressed: () {
                  Scaffold.of(context).openDrawer();
                },
              )
            : Padding(
                padding: const EdgeInsets.only(left: AppSpacing.lg),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Image.asset(
                      'assets/images/logo.png',
                      width: 28.0,
                      height: 28.0,
                      fit: BoxFit.contain,
                    ),
                    AppSpacing.gapSm,
                    Text(
                      'BloodLink',
                      style: AppTypography.headingSm.copyWith(
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              );
      },
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleBack(context);
      },
      child: Scaffold(
        appBar: PreferredSize(
          preferredSize: const Size.fromHeight(70.0),
          child: Container(
            decoration: BoxDecoration(
              color: topBarBgColor,
              border: Border(
                bottom: BorderSide(color: topBarBorderColor, width: 1.5),
              ),
            ),
            child: SafeArea(
              child: Center(
                child: AppBar(
                  automaticallyImplyLeading: false,
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  leadingWidth: isMobileView ? 56.0 : 220.0,
                  leading: leadingWidget,
                  centerTitle: true,
                  title: isMobileView
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Image.asset(
                              'assets/images/logo.png',
                              width: 24.0,
                              height: 24.0,
                              fit: BoxFit.contain,
                            ),
                            AppSpacing.gapSm,
                            Text(
                              'BloodLink',
                              style: AppTypography.headingSm.copyWith(
                                fontWeight: FontWeight.bold,
                                color: isDark
                                    ? Colors.white
                                    : AppColors.textPrimary,
                              ),
                            ),
                          ],
                        )
                      : null,
                  actions: [
                    if (_selectedIndex == 5) ...[
                      IconButton(
                        tooltip: 'Mark all read',
                        icon: Icon(
                          Icons.done_all,
                          color: unreadCount > 0
                              ? (isDark
                                    ? const Color(0xFF2EC4B6)
                                    : AppColors.primary)
                              : Colors.grey.withValues(alpha: 0.5),
                        ),
                        onPressed: unreadCount > 0 && admin.uid.isNotEmpty
                            ? () async {
                                await notifProvider.markAllAsRead(admin.uid);
                                if (context.mounted) {
                                  AppDialogs.showSuccessSnack(
                                    context,
                                    'All notifications marked as read.',
                                  );
                                }
                              }
                            : null,
                      ),
                      IconButton(
                        tooltip: 'Clear all',
                        icon: Icon(
                          Icons.delete_sweep_outlined,
                          color: notifProvider.notifications.isNotEmpty
                              ? AppColors.danger
                              : Colors.grey.withValues(alpha: 0.5),
                        ),
                        onPressed:
                            notifProvider.notifications.isNotEmpty &&
                                admin.uid.isNotEmpty
                            ? () async {
                                final confirm = await showDialog<bool>(
                                  context: context,
                                  builder: (context) => AlertDialog(
                                    title: const Text(
                                      'Clear All Notifications',
                                    ),
                                    content: const Text(
                                      'Are you sure you want to permanently clear all notifications from your inbox?',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(context, false),
                                        child: const Text('Cancel'),
                                      ),
                                      TextButton(
                                        style: TextButton.styleFrom(
                                          foregroundColor: AppColors.danger,
                                        ),
                                        onPressed: () =>
                                            Navigator.pop(context, true),
                                        child: const Text('Clear All'),
                                      ),
                                    ],
                                  ),
                                );
                                if (confirm == true) {
                                  await notifProvider.clearAll(admin.uid);
                                  if (context.mounted) {
                                    AppDialogs.showSuccessSnack(
                                      context,
                                      'All notifications cleared.',
                                    );
                                  }
                                }
                              }
                            : null,
                      ),
                    ],
                    // Theme Toggle
                    IconButton(
                      icon: Icon(
                        isDark
                            ? Icons.light_mode_outlined
                            : Icons.dark_mode_outlined,
                        color: isDark
                            ? AppColors.darkTextSecondary
                            : AppColors.textSecondary,
                      ),
                      onPressed: () async {
                        final nextMode = isDark
                            ? ThemeMode.light
                            : ThemeMode.dark;
                        await themeProvider.setThemeMode(nextMode);
                      },
                    ),
                    // Notifications dropdown overlay
                    _buildNotificationMenu(
                      context,
                      isDark,
                      unreadCount,
                      notifProvider.notifications,
                    ),
                    AppSpacing.gapSm,
                    // Profile Dropdown Button
                    _buildProfileMenu(context, isDark, admin, unreadCount),
                  ],
                ),
              ),
            ),
          ),
        ),
        drawer: isMobileView
            ? Drawer(
                child: _buildDrawerContent(
                  context,
                  isDark,
                  false,
                  navigationItems,
                ),
              )
            : null,
        body: Row(
          children: [
            if (!isMobileView) ...[
              SizedBox(
                width: isLargeDesktop ? 260.0 : 72.0,
                child: NavigationRail(
                  selectedIndex: _selectedIndex >= navigationItems.length
                      ? null
                      : _selectedIndex,
                  onDestinationSelected: (index) {
                    setState(() => _selectedIndex = index);
                  },
                  extended: isLargeDesktop,
                  minWidth: 72.0,
                  elevation: 1,
                  backgroundColor: isDark
                      ? const Color(0xFF071412)
                      : AppColors.surface,
                  destinations: navigationItems,
                  labelType: isLargeDesktop
                      ? null
                      : NavigationRailLabelType.none,
                  indicatorColor: isDark
                      ? const Color(0xFF143029)
                      : AppColors.primarySurface,
                  selectedIconTheme: IconThemeData(
                    color: isDark ? const Color(0xFF2EC4B6) : AppColors.primary,
                    size: 24.0,
                  ),
                  unselectedIconTheme: IconThemeData(
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.textSecondary,
                    size: 24.0,
                  ),
                  selectedLabelTextStyle: AppTypography.label.copyWith(
                    color: isDark ? const Color(0xFF2EC4B6) : AppColors.primary,
                  ),
                  unselectedLabelTextStyle: AppTypography.bodyMd.copyWith(
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.textSecondary,
                  ),
                  trailing: Expanded(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                        ),
                        child: isLargeDesktop
                            ? Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _LogoutButton(onTap: () => _logout(context)),
                                  AppSpacing.gapMd,
                                  const Divider(height: 1),
                                  const Padding(
                                    padding: EdgeInsets.symmetric(
                                      vertical: AppSpacing.sm,
                                    ),
                                    child: _AdminFooterCredits(),
                                  ),
                                ],
                              )
                            : Tooltip(
                                message: 'Log Out',
                                child: Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    onTap: () => _logout(context),
                                    borderRadius: BorderRadius.circular(
                                      AppSpacing.radiusMd,
                                    ),
                                    child: Container(
                                      width: 44.0,
                                      height: 44.0,
                                      decoration: BoxDecoration(
                                        color: AppColors.danger.withValues(
                                          alpha: isDark ? 0.14 : 0.08,
                                        ),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: AppColors.danger.withValues(
                                            alpha: 0.3,
                                          ),
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.power_settings_new_rounded,
                                        color: AppColors.danger,
                                        size: 20.0,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
              ),
              const VerticalDivider(width: 1),
            ],
            Expanded(child: MaxWidthBox(child: _pages[_clampedIndex])),
          ],
        ),
      ), // Scaffold
    ); // PopScope
  }
}

/// A distinct, intentional-looking log-out control — a soft danger-tinted
/// pill with the action icon in its own circular chip — used in both the
/// desktop NavigationRail and the mobile Drawer footer instead of a bare
/// [IconButton], so it doesn't read as just another nav icon.
class _LogoutButton extends StatelessWidget {
  final VoidCallback onTap;

  const _LogoutButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Tooltip(
      message: 'Log out of the admin panel',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
          child: Container(
            width: 200.0,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: AppColors.danger.withValues(alpha: isDark ? 0.14 : 0.08),
              borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
              border: Border.all(
                color: AppColors.danger.withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(AppSpacing.xs),
                  decoration: const BoxDecoration(
                    color: AppColors.danger,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.power_settings_new_rounded,
                    color: Colors.white,
                    size: 16.0,
                  ),
                ),
                AppSpacing.gapSm,
                Text(
                  'Log Out',
                  style: AppTypography.label.copyWith(
                    color: AppColors.danger,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Academic project credit block shown beneath the logout control in both
/// the desktop rail and the mobile drawer footer.
class _AdminFooterCredits extends StatelessWidget {
  const _AdminFooterCredits();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark
        ? AppColors.darkTextSecondary
        : AppColors.textSecondary;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'DEVELOPMENT OF AN INTELLIGENT BLOOD BANK '
          'MANAGEMENT SYSTEM WITH REAL-TIME NOTIFICATION '
          'AND DONOR TRACKING',
          textAlign: TextAlign.center,
          style: AppTypography.caption.copyWith(
            color: muted.withValues(alpha: 0.85),
            fontSize: 9.0,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5,
            height: 1.5,
          ),
        ),
        AppSpacing.gapSm,
        Text(
          'PREPARED BY',
          style: AppTypography.caption.copyWith(
            color: AppColors.primary.withValues(alpha: isDark ? 0.85 : 0.75),
            fontSize: 9.0,
            fontWeight: FontWeight.bold,
            letterSpacing: 2.0,
          ),
        ),
        AppSpacing.gapXxs,
        Text(
          'Oyebamiji Islamiyah Abiodun',
          textAlign: TextAlign.center,
          style: AppTypography.label.copyWith(
            color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 12.0,
          ),
        ),
        Text(
          'SW2024011',
          style: AppTypography.caption.copyWith(
            color: muted,
            fontSize: 9.5,
            letterSpacing: 1.2,
          ),
        ),
      ],
    );
  }
}
