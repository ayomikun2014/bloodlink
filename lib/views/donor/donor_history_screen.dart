import 'package:bloodlink/widgets/app_scaffold.dart';
// ============================================================================
// lib/views/donor/donor_history_screen.dart
//
// Timeline display of past blood donations for the authenticated donor.
// Highlights donation counts and gamified reward badges (Bronze, Silver, Gold, etc.).
// ============================================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_typography.dart';
import 'package:bloodlink/core/utils/date_helper.dart';
import 'package:bloodlink/providers/donation_provider.dart';
import 'package:bloodlink/widgets/app_card.dart';
import 'package:bloodlink/widgets/empty_state.dart';
import 'package:bloodlink/widgets/stat_card.dart';

/// Renders a list of donation history details.
class DonorHistoryScreen extends StatelessWidget {
  const DonorHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final donationProvider = context.watch<DonationProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final donations = donationProvider.donations;
    final total = donations.length;

    // Gamification level mapping
    final String tierName;
    final Color tierColor;
    final IconData tierIcon;
    final String tierEmoji;
    final int nextTierLimit;
    final String nextTierName;

    if (total >= 6) {
      tierName = 'Platinum Tier';
      tierColor = AppColors.tierPlatinum;
      tierIcon = Icons.military_tech;
      tierEmoji = '👑';
      nextTierLimit = 6;
      nextTierName = '';
    } else if (total >= 4) {
      tierName = 'Gold Tier';
      tierColor = AppColors.tierGold;
      tierIcon = Icons.emoji_events;
      tierEmoji = '🥇';
      nextTierLimit = 6;
      nextTierName = 'Platinum';
    } else if (total >= 2) {
      tierName = 'Silver Tier';
      tierColor = AppColors.tierSilver;
      tierIcon = Icons.stars_sharp;
      tierEmoji = '🥈';
      nextTierLimit = 4;
      nextTierName = 'Gold';
    } else {
      tierName = 'Bronze Tier';
      tierColor = AppColors.tierBronze;
      tierIcon = Icons.workspace_premium_outlined;
      tierEmoji = '🥉';
      nextTierLimit = 2;
      nextTierName = 'Silver';
    }

    final double progress;
    final String progressText;

    if (total >= 6) {
      progress = 1.0;
      progressText = 'Ultimate Savior status achieved!';
    } else {
      final currentTierStart = nextTierLimit == 2
          ? 0
          : (nextTierLimit == 4 ? 2 : 4);
      final needed = nextTierLimit - total;
      progress =
          ((total - currentTierStart) / (nextTierLimit - currentTierStart))
              .clamp(0.0, 1.0);
      progressText =
          '$needed more donation${needed > 1 ? "s" : ""} to $nextTierName!';
    }

    return AppScaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Donation History'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500.0),
            child: donations.isEmpty
                ? const SingleChildScrollView(
                    physics: AlwaysScrollableScrollPhysics(),
                    child: EmptyState(
                      icon: Icons.history_edu_rounded,
                      title: 'No Donations Yet',
                      message:
                          'Your donation records will appear here once you make your first donation. Start saving lives today!',
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Summaries Row
                      Padding(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        child: Row(
                          children: [
                            Expanded(
                              child: StatCard(
                                icon: Icons.history,
                                value: '$total',
                                label: 'Total Donations',
                                color: AppColors.primary,
                              ),
                            ),
                            AppSpacing.gapMd,
                            Expanded(
                              child: AppCard(
                                color: tierColor.withValues(
                                  alpha: isDark ? 0.12 : 0.08,
                                ),
                                border: BorderSide(
                                  color: tierColor.withValues(alpha: 0.35),
                                  width: 1.5,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Row(
                                          children: [
                                            Icon(
                                              tierIcon,
                                              color: tierColor,
                                              size: 18.0,
                                            ),
                                            AppSpacing.gapXxs,
                                            Text(
                                              'DONOR STATUS',
                                              style: AppTypography.label
                                                  .copyWith(
                                                    color: isDark
                                                        ? AppColors
                                                              .darkTextSecondary
                                                        : AppColors
                                                              .textSecondary,
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 10.0,
                                                    letterSpacing: 0.5,
                                                  ),
                                            ),
                                          ],
                                        ),
                                        AnimatedEmoji(emoji: tierEmoji),
                                      ],
                                    ),
                                    AppSpacing.gapXs,
                                    Text(
                                      tierName,
                                      style: AppTypography.headingSm.copyWith(
                                        color: isDark
                                            ? AppColors.darkTextPrimary
                                            : AppColors.textPrimary,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    AppSpacing.gapSm,
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(4.0),
                                      child: LinearProgressIndicator(
                                        value: progress,
                                        backgroundColor: isDark
                                            ? Colors.white.withValues(
                                                alpha: 0.1,
                                              )
                                            : Colors.black.withValues(
                                                alpha: 0.05,
                                              ),
                                        valueColor:
                                            AlwaysStoppedAnimation<Color>(
                                              tierColor,
                                            ),
                                        minHeight: 6.0,
                                      ),
                                    ),
                                    AppSpacing.gapXs,
                                    Text(
                                      progressText,
                                      style: AppTypography.caption.copyWith(
                                        color: isDark
                                            ? AppColors.darkTextSecondary
                                            : AppColors.textSecondary,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                        ),
                        child: Text(
                          'Your Timeline',
                          style: AppTypography.headingSm,
                        ),
                      ),
                      AppSpacing.gapMd,

                      Expanded(
                        child: ListView.separated(
                          padding: const EdgeInsets.only(
                            left: AppSpacing.lg,
                            right: AppSpacing.lg,
                            bottom: AppSpacing.lg,
                          ),
                          itemCount: donations.length,
                          separatorBuilder: (context, index) =>
                              AppSpacing.gapMd,
                          itemBuilder: (context, index) {
                            final donation = donations[index];
                            return AppCard(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(
                                      AppSpacing.sm,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? AppColors.darkPrimary.withValues(
                                              alpha: 0.1,
                                            )
                                          : AppColors.primary.withValues(
                                              alpha: 0.08,
                                            ),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.bloodtype_outlined,
                                      color: AppColors.primary,
                                      size: 24.0,
                                    ),
                                  ),
                                  AppSpacing.gapMd,
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          donation.location,
                                          style: AppTypography.bodyLg.copyWith(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        AppSpacing.gapXxs,
                                        Text(
                                          'Date: ${DateHelper.formatDate(donation.donationDate)}',
                                          style: AppTypography.bodySm.copyWith(
                                            color: isDark
                                                ? AppColors.darkTextSecondary
                                                : AppColors.textSecondary,
                                          ),
                                        ),
                                        Text(
                                          'Volume: ${donation.volumeMl} mL',
                                          style: AppTypography.bodySm.copyWith(
                                            color: isDark
                                                ? AppColors.darkTextSecondary
                                                : AppColors.textSecondary,
                                          ),
                                        ),
                                        if (donation.notes != null &&
                                            donation.notes!.isNotEmpty) ...[
                                          AppSpacing.gapXs,
                                          Text(
                                            'Notes: ${donation.notes}',
                                            style: AppTypography.bodySm
                                                .copyWith(
                                                  fontStyle: FontStyle.italic,
                                                  color: isDark
                                                      ? AppColors
                                                            .darkTextSecondary
                                                      : AppColors.textSecondary,
                                                ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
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

/// A highly polished, micro-animating emoji widget that pulses and rotates.
class AnimatedEmoji extends StatefulWidget {
  final String emoji;
  const AnimatedEmoji({super.key, required this.emoji});

  @override
  State<AnimatedEmoji> createState() => _AnimatedEmojiState();
}

class _AnimatedEmojiState extends State<AnimatedEmoji>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;
  late final Animation<double> _rotationAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat(reverse: true);

    _scaleAnimation = Tween<double>(begin: 0.95, end: 1.15).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 1.0, curve: Curves.easeInOut),
      ),
    );

    _rotationAnimation = Tween<double>(begin: -0.08, end: 0.08).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 1.0, curve: Curves.easeInOut),
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Transform.scale(
          scale: _scaleAnimation.value,
          child: Transform.rotate(
            angle: _rotationAnimation.value,
            child: Text(
              widget.emoji,
              style: const TextStyle(fontSize: 22.0, height: 1.0),
            ),
          ),
        );
      },
    );
  }
}
