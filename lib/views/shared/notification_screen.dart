// ============================================================================
// lib/views/shared/notification_screen.dart
//
// Responsive, high-fidelity Notification Center view.
// Fits perfectly inside desktop split-pane grids and collapses to a clean,
// touch-optimized tabbed inbox on mobile viewports.
// Uses existing project AppColors and AppTypography.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_typography.dart';
import 'package:bloodlink/models/notification_model.dart';
import 'package:bloodlink/providers/auth_provider.dart';
import 'package:bloodlink/providers/notification_provider.dart';
import 'package:bloodlink/providers/request_provider.dart';
import 'package:bloodlink/services/request_service.dart';
import 'package:bloodlink/core/routing/app_routes.dart';
import 'package:bloodlink/widgets/app_scaffold.dart';
import 'package:bloodlink/widgets/empty_state.dart';
import 'package:bloodlink/widgets/app_dialogs.dart';

class NotificationScreen extends StatefulWidget {
  final bool isEmbedded;

  const NotificationScreen({super.key, this.isEmbedded = false});

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  String _searchQuery = '';
  String _selectedFilter =
      'all'; // 'all', 'unread', 'request', 'eligibility', 'system', 'reminder'
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final notifProvider = context.watch<NotificationProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final uid = authProvider.currentUser.uid;
    final notifications = notifProvider.notifications;

    // Filter logic
    final filteredByTab = notifications.where((n) {
      if (_selectedFilter == 'unread') return !n.isRead;
      if (_selectedFilter == 'request')
        return n.type == NotificationType.request;
      if (_selectedFilter == 'eligibility')
        return n.type == NotificationType.eligibility;
      if (_selectedFilter == 'system') return n.type == NotificationType.system;
      if (_selectedFilter == 'reminder')
        return n.type == NotificationType.reminder;
      return true; // 'all'
    }).toList();

    final finalFiltered = filteredByTab.where((n) {
      if (_searchQuery.isEmpty) return true;
      final query = _searchQuery.toLowerCase();
      return n.title.toLowerCase().contains(query) ||
          n.body.toLowerCase().contains(query);
    }).toList();

    // Counts for sidebar badges
    final totalCount = notifications.length;
    final unreadCount = notifications.where((n) => !n.isRead).length;
    final requestCount = notifications
        .where((n) => !n.isRead && n.type == NotificationType.request)
        .length;
    final eligibilityCount = notifications
        .where((n) => !n.isRead && n.type == NotificationType.eligibility)
        .length;
    final systemCount = notifications
        .where((n) => !n.isRead && n.type == NotificationType.system)
        .length;
    final transitCount = notifications
        .where((n) => !n.isRead && n.type == NotificationType.reminder)
        .length;

    Widget mainContent = LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 850;

        if (isMobile) {
          return _buildMobileLayout(
            context,
            isDark,
            uid,
            notifProvider,
            finalFiltered,
            totalCount,
            unreadCount,
            requestCount,
            eligibilityCount,
            systemCount,
            transitCount,
          );
        } else {
          return _buildDesktopLayout(
            context,
            isDark,
            uid,
            notifProvider,
            finalFiltered,
            totalCount,
            unreadCount,
            requestCount,
            eligibilityCount,
            systemCount,
            transitCount,
          );
        }
      },
    );

    if (widget.isEmbedded) {
      return Container(
        color: isDark ? const Color(0xFF071412) : AppColors.background,
        child: mainContent,
      );
    }

    return AppScaffold(
      appBar: AppBar(
        title: const Text('Notification Center'),
        elevation: 0,
        backgroundColor: isDark ? const Color(0xFF071412) : AppColors.surface,
        actions: [
          IconButton(
            tooltip: 'Mark all read',
            icon: Icon(
              Icons.done_all,
              color: unreadCount > 0
                  ? (isDark ? const Color(0xFF2EC4B6) : AppColors.primary)
                  : Colors.grey.withValues(alpha: 0.5),
            ),
            onPressed: unreadCount > 0 && uid.isNotEmpty
                ? () async {
                    await notifProvider.markAllAsRead(uid);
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
              color: totalCount > 0
                  ? AppColors.danger
                  : Colors.grey.withValues(alpha: 0.5),
            ),
            onPressed: totalCount > 0 && uid.isNotEmpty
                ? () async {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: const Text('Clear All Notifications'),
                        content: const Text(
                          'Are you sure you want to permanently clear all notifications from your inbox?',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context, false),
                            child: const Text('Cancel'),
                          ),
                          TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.danger,
                            ),
                            onPressed: () => Navigator.pop(context, true),
                            child: const Text('Clear All'),
                          ),
                        ],
                      ),
                    );
                    if (confirm == true) {
                      await notifProvider.clearAll(uid);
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
          AppSpacing.gapSm,
        ],
      ),
      body: Container(
        color: isDark ? const Color(0xFF071412) : AppColors.background,
        child: SafeArea(child: mainContent),
      ),
    );
  }

  // ── Mobile Layout ─────────────────────────────────────────────────────────

  Widget _buildMobileLayout(
    BuildContext context,
    bool isDark,
    String uid,
    NotificationProvider notifProvider,
    List<NotificationModel> finalFiltered,
    int totalCount,
    int unreadCount,
    int requestCount,
    int eligibilityCount,
    int systemCount,
    int transitCount,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Title & Stats Header
        Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Notification Center',
                style: AppTypography.headingMd.copyWith(
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : AppColors.textPrimary,
                ),
              ),
              AppSpacing.gapXxs,
              Text(
                'Manage compatibility requests, eligibilities, and donor transit events.',
                style: AppTypography.caption.copyWith(
                  color: isDark
                      ? AppColors.darkTextSecondary
                      : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),

        // Horizontal Category Chips
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            children: [
              _buildFilterChip('all', 'All', totalCount, isDark),
              _buildFilterChip(
                'unread',
                'Unread',
                unreadCount,
                isDark,
                badgeColor: AppColors.danger,
              ),
              _buildFilterChip('request', 'Requests 🩸', requestCount, isDark),
              _buildFilterChip(
                'eligibility',
                'Eligibility ✅',
                eligibilityCount,
                isDark,
              ),
              _buildFilterChip('system', 'System ⚙️', systemCount, isDark),
              _buildFilterChip('reminder', 'Transit ⏰', transitCount, isDark),
            ],
          ),
        ),

        AppSpacing.gapMd,

        // Search Field
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          child: _buildSearchField(isDark),
        ),

        AppSpacing.gapMd,

        // Notifications List
        Expanded(
          child: notifProvider.isLoading
              ? const Center(child: CircularProgressIndicator())
              : finalFiltered.isEmpty
              ? const EmptyState(
                  icon: Icons.notifications_off_outlined,
                  title: 'No notifications found',
                  message: 'Try adjusting your filters or search keywords.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  itemCount: finalFiltered.length,
                  separatorBuilder: (context, index) => AppSpacing.gapMd,
                  itemBuilder: (context, index) {
                    return _buildNotificationCard(
                      context,
                      finalFiltered[index],
                      isDark,
                    );
                  },
                ),
        ),
      ],
    );
  }

  // ── Desktop Layout ────────────────────────────────────────────────────────

  Widget _buildDesktopLayout(
    BuildContext context,
    bool isDark,
    String uid,
    NotificationProvider notifProvider,
    List<NotificationModel> finalFiltered,
    int totalCount,
    int unreadCount,
    int requestCount,
    int eligibilityCount,
    int systemCount,
    int transitCount,
  ) {
    final panelBgColor = isDark ? const Color(0xFF0C1D18) : Colors.white;
    final borderColor = isDark ? const Color(0xFF142E29) : AppColors.outline;

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Notification Center',
                style: AppTypography.headingLg.copyWith(
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : AppColors.textPrimary,
                ),
              ),
              AppSpacing.gapXxs,
              Text(
                'Manage real-time compatibility notifications, eligibility updates, and donor transit events.',
                style: AppTypography.bodyMd.copyWith(
                  color: isDark
                      ? AppColors.darkTextSecondary
                      : AppColors.textSecondary,
                ),
              ),
            ],
          ),

          AppSpacing.gapLg,

          // Main Split Panes
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Left Filter Sidebar (fixed width)
                SizedBox(
                  width: 280,
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        // Sidebar Main Panel
                        Container(
                          padding: const EdgeInsets.symmetric(
                            vertical: AppSpacing.md,
                          ),
                          decoration: BoxDecoration(
                            color: panelBgColor,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: borderColor),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.md,
                                  vertical: 8,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.tune_outlined,
                                      size: 14,
                                      color: isDark
                                          ? const Color(0xFF2EC4B6)
                                          : AppColors.primary,
                                    ),
                                    AppSpacing.gapSm,
                                    Text(
                                      'FILTER INBOX',
                                      style: AppTypography.label.copyWith(
                                        fontWeight: FontWeight.bold,
                                        color: isDark
                                            ? const Color(0xFF2EC4B6)
                                            : AppColors.primary,
                                        letterSpacing: 1.2,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              AppSpacing.gapSm,
                              _buildSidebarTile(
                                'all',
                                'All Notifications',
                                totalCount,
                                isDark,
                              ),
                              _buildSidebarTile(
                                'unread',
                                'Unread Only',
                                unreadCount,
                                isDark,
                                activeColor: AppColors.danger,
                              ),
                              _buildSidebarTile(
                                'request',
                                'Request Alerts 🩸',
                                requestCount,
                                isDark,
                              ),
                              _buildSidebarTile(
                                'eligibility',
                                'Eligibility Updates ✅',
                                eligibilityCount,
                                isDark,
                              ),
                              _buildSidebarTile(
                                'system',
                                'System Messages ⚙️',
                                systemCount,
                                isDark,
                              ),
                              _buildSidebarTile(
                                'reminder',
                                'Transit Reminders ⏰',
                                transitCount,
                                isDark,
                              ),
                            ],
                          ),
                        ),
                        AppSpacing.gapLg,
                        // "Continuous Tuning" Card
                        Container(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF041B17)
                                : AppColors.primarySurface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isDark
                                  ? const Color(0xFF142E29)
                                  : AppColors.primary.withValues(alpha: 0.15),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.bolt_outlined,
                                    color: isDark
                                        ? const Color(0xFF2EC4B6)
                                        : AppColors.primary,
                                    size: 18,
                                  ),
                                  AppSpacing.gapSm,
                                  Text(
                                    'Real-time Tracking',
                                    style: AppTypography.bodyMd.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: isDark
                                          ? Colors.white
                                          : AppColors.primary,
                                    ),
                                  ),
                                ],
                              ),
                              AppSpacing.gapSm,
                              Text(
                                'Our system filters donor compatibility and monitors transit paths in real-time. Check back regularly to secure immediate lifelines.',
                                style: AppTypography.caption.copyWith(
                                  color: isDark
                                      ? AppColors.darkTextSecondary
                                      : AppColors.textSecondary,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                AppSpacing.gapLg,

                // Right Main List Pane
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildSearchField(isDark),
                      AppSpacing.gapLg,
                      Expanded(
                        child: notifProvider.isLoading
                            ? const Center(child: CircularProgressIndicator())
                            : finalFiltered.isEmpty
                            ? EmptyState(
                                icon: Icons.notifications_off_outlined,
                                title: 'Inbox is clear',
                                message:
                                    'No notifications found for "$_selectedFilter" category${_searchQuery.isNotEmpty ? ' matching "$_searchQuery"' : ''}.',
                              )
                            : ListView.separated(
                                itemCount: finalFiltered.length,
                                separatorBuilder: (context, index) =>
                                    AppSpacing.gapMd,
                                itemBuilder: (context, index) {
                                  return _buildNotificationCard(
                                    context,
                                    finalFiltered[index],
                                    isDark,
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Widgets Helpers ───────────────────────────────────────────────────────

  Widget _buildSearchField(bool isDark) {
    return TextField(
      controller: _searchController,
      onChanged: (val) => setState(() => _searchQuery = val),
      decoration: InputDecoration(
        hintText: 'Search notifications content or tag keywords...',
        prefixIcon: Icon(
          Icons.search_outlined,
          color: isDark ? AppColors.darkTextSecondary : AppColors.textSecondary,
        ),
        suffixIcon: _searchQuery.isNotEmpty
            ? IconButton(
                icon: const Icon(Icons.clear),
                onPressed: () {
                  _searchController.clear();
                  setState(() => _searchQuery = '');
                },
              )
            : null,
        filled: true,
        fillColor: isDark ? const Color(0xFF0C1D18) : Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: isDark ? const Color(0xFF142E29) : AppColors.outline,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: isDark ? const Color(0xFF142E29) : AppColors.outline,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: isDark ? const Color(0xFF2EC4B6) : AppColors.primary,
            width: 1.5,
          ),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
      ),
    );
  }

  Widget _buildFilterChip(
    String filter,
    String label,
    int count,
    bool isDark, {
    Color? badgeColor,
  }) {
    final isSelected = _selectedFilter == filter;
    final activeBgColor = isDark
        ? const Color(0xFF143029)
        : AppColors.primarySurface;
    final activeTextColor = isDark
        ? const Color(0xFF2EC4B6)
        : AppColors.primary;

    return Padding(
      padding: const EdgeInsets.only(right: 8.0),
      child: FilterChip(
        selected: isSelected,
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                color: isSelected
                    ? activeTextColor
                    : (isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.textSecondary),
              ),
            ),
            if (count > 0) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color:
                      badgeColor ??
                      (isDark ? const Color(0xFF142E29) : AppColors.outline),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: badgeColor != null
                        ? Colors.white
                        : (isDark ? Colors.white : AppColors.textPrimary),
                  ),
                ),
              ),
            ],
          ],
        ),
        onSelected: (bool selected) {
          setState(() => _selectedFilter = filter);
        },
        backgroundColor: isDark ? const Color(0xFF0C1D18) : Colors.white,
        selectedColor: activeBgColor,
        checkmarkColor: activeTextColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color: isSelected
                ? (isDark
                      ? const Color(0xFF142E29)
                      : AppColors.primary.withValues(alpha: 0.3))
                : (isDark ? const Color(0xFF142E29) : AppColors.outline),
          ),
        ),
      ),
    );
  }

  Widget _buildSidebarTile(
    String filter,
    String label,
    int count,
    bool isDark, {
    Color? activeColor,
  }) {
    final isSelected = _selectedFilter == filter;
    final activeTextColor =
        activeColor ?? (isDark ? const Color(0xFF2EC4B6) : AppColors.primary);
    final tileColor = isSelected
        ? (isDark
              ? const Color(0xFF142321)
              : AppColors.primary.withValues(alpha: 0.05))
        : Colors.transparent;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 2),
      child: Material(
        color: tileColor,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: () => setState(() => _selectedFilter = filter),
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 11),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: AppTypography.bodyMd.copyWith(
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.normal,
                      color: isSelected
                          ? activeTextColor
                          : (isDark
                                ? AppColors.darkTextPrimary
                                : AppColors.textPrimary),
                    ),
                  ),
                ),
                if (count > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? (activeColor ??
                                (isDark
                                    ? const Color(0xFF143029)
                                    : AppColors.primarySurface))
                          : (isDark
                                ? const Color(0xFF142E29)
                                : AppColors.outline.withValues(alpha: 0.5)),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '$count',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: isSelected
                            ? (activeColor != null
                                  ? Colors.white
                                  : activeTextColor)
                            : (isDark ? Colors.white : AppColors.textPrimary),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNotificationCard(
    BuildContext context,
    NotificationModel item,
    bool isDark,
  ) {
    final config = _getTypeConfig(item.type);
    final cardBgColor = isDark ? const Color(0xFF0C1D18) : Colors.white;
    final borderColor = isDark ? const Color(0xFF142E29) : AppColors.outline;

    return InkWell(
      onTap: () => _openNotificationDetail(context, item),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        decoration: BoxDecoration(
          color: cardBgColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: item.isRead
                ? borderColor
                : (isDark
                      ? const Color(0xFF1D4A44)
                      : AppColors.primary.withValues(alpha: 0.3)),
            width: item.isRead ? 1.0 : 1.5,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(11),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Beautiful Side colored indicator bar (as in the first image!)
              Container(
                width: 5,
                height: 76,
                color: item.isRead ? Colors.transparent : config.color,
              ),
              AppSpacing.gapMd,
              // Leading circular icon container
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: config.color.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(config.icon, color: config.color, size: 20.0),
              ),
              AppSpacing.gapMd,
              // Details
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              item.title,
                              style: AppTypography.bodyMd.copyWith(
                                fontWeight: item.isRead
                                    ? FontWeight.normal
                                    : FontWeight.bold,
                                color: isDark
                                    ? Colors.white
                                    : AppColors.textPrimary,
                              ),
                            ),
                          ),
                          Text(
                            item.timeAgo,
                            style: AppTypography.caption.copyWith(
                              color: isDark
                                  ? AppColors.darkTextSecondary.withValues(
                                      alpha: 0.7,
                                    )
                                  : AppColors.textSecondary.withValues(
                                      alpha: 0.7,
                                    ),
                            ),
                          ),
                          const SizedBox(width: 16),
                        ],
                      ),
                      AppSpacing.gapXxs,
                      Padding(
                        padding: const EdgeInsets.only(right: 16.0),
                        child: Text(
                          item.body,
                          style: AppTypography.bodySm.copyWith(
                            color: isDark
                                ? AppColors.darkTextSecondary
                                : AppColors.textSecondary,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      AppSpacing.gapSm,
                      Row(
                        children: [
                          // Category capsule badge
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: config.color.withValues(
                                alpha: isDark ? 0.15 : 0.08,
                              ),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              item.type.name.toUpperCase(),
                              style: AppTypography.caption.copyWith(
                                color: config.color,
                                fontWeight: FontWeight.bold,
                                fontSize: 9,
                              ),
                            ),
                          ),
                          const Spacer(),
                          if (!item.isRead) ...[
                            TextButton(
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: () {
                                context.read<NotificationProvider>().markAsRead(
                                  item.id,
                                );
                              },
                              child: Text(
                                'Mark as Read',
                                style: AppTypography.caption.copyWith(
                                  color: isDark
                                      ? const Color(0xFF2EC4B6)
                                      : AppColors.primary,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openNotificationDetail(BuildContext context, NotificationModel item) {
    final notifProvider = context.read<NotificationProvider>();
    if (!item.isRead) {
      notifProvider.markAsRead(item.id);
    }

    final config = _getTypeConfig(item.type);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: config.color.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(config.icon, color: config.color, size: 20.0),
              ),
              AppSpacing.gapMd,
              Expanded(
                child: Text(
                  item.title,
                  style: AppTypography.headingSm.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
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
            if (item.requestId != null)
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  ),
                ),
                icon: const Icon(Icons.arrow_forward, size: 16),
                label: const Text('View Request'),
                onPressed: () async {
                  Navigator.of(context).pop(); // Close dialog

                  // Show loading
                  AppDialogs.showLoadingDialog(
                    context,
                    message: 'Opening request details...',
                  );

                  try {
                    final reqModel = await RequestService().getRequest(
                      item.requestId!,
                    );
                    if (!context.mounted) return;
                    AppDialogs.hideLoadingDialog(context);

                    if (reqModel != null) {
                      context.read<RequestProvider>().selectRequest(reqModel);
                      Navigator.pushNamed(context, AppRoutes.requestDetail);
                    } else {
                      AppDialogs.showErrorSnack(
                        context,
                        'This blood request is no longer available.',
                      );
                    }
                  } catch (e) {
                    if (context.mounted) {
                      AppDialogs.hideLoadingDialog(context);
                      AppDialogs.showErrorSnack(
                        context,
                        'Could not retrieve request details.',
                      );
                    }
                  }
                },
              ),
          ],
        );
      },
    );
  }

  _TypeConfig _getTypeConfig(NotificationType type) {
    switch (type) {
      case NotificationType.request:
        return const _TypeConfig(Icons.water_drop, AppColors.primary);
      case NotificationType.eligibility:
        return const _TypeConfig(Icons.check_circle_outline, AppColors.success);
      case NotificationType.system:
        return const _TypeConfig(Icons.info_outline, AppColors.info);
      case NotificationType.reminder:
        return const _TypeConfig(Icons.alarm_on, AppColors.warning);
    }
  }
}

class _TypeConfig {
  final IconData icon;
  final Color color;

  const _TypeConfig(this.icon, this.color);
}
