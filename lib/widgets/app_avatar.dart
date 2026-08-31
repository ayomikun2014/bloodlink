// ============================================================================
// lib/widgets/app_avatar.dart
//
// Profile photo wrapper. Displays user avatar images or falls back to initials.
// Includes customizable edit overlays for profile screens.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_typography.dart';

/// Renders a profile image or initials fallback.
class AppAvatar extends StatelessWidget {
  final String? photoUrl;
  final String name;
  final double size;
  final VoidCallback? onTap;
  final bool showEditBadge;

  const AppAvatar({
    super.key,
    required this.photoUrl,
    required this.name,
    this.size = AppSpacing.avatarMd,
    this.onTap,
    this.showEditBadge = false,
  });

  /// Extracts initials (e.g. "John Doe" -> "JD").
  String get _initials {
    final cleaned = name.trim();
    if (cleaned.isEmpty) return '?';
    final parts = cleaned.split(RegExp(r'\s+'));
    if (parts.length > 1) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return cleaned[0].toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final hasImage = photoUrl != null && photoUrl!.isNotEmpty;

    Widget avatarContent;
    if (hasImage) {
      avatarContent = CachedNetworkImage(
        imageUrl: photoUrl!,
        width: size,
        height: size,
        fit: BoxFit.cover,
        placeholder: (context, url) => Container(
          color: theme.colorScheme.surfaceContainerHighest,
          child: const Center(
            child: SizedBox(
              width: 16.0,
              height: 16.0,
              child: CircularProgressIndicator(strokeWidth: 2.0),
            ),
          ),
        ),
        errorWidget: (context, url, error) => Container(
          color: theme.colorScheme.surfaceContainerHighest,
          child: const Icon(Icons.error_outline, size: 16.0),
        ),
      );
    } else {
      // Initials fallback
      avatarContent = Container(
        width: size,
        height: size,
        color: isDark ? AppColors.darkSurfaceVariant : AppColors.primarySurface,
        child: Center(
          child: Text(
            _initials,
            style: AppTypography.label.copyWith(
              color: isDark ? AppColors.darkPrimary : AppColors.primary,
              fontSize: size * 0.38,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      );
    }

    Widget avatarWidget = ClipRRect(
      borderRadius: BorderRadius.circular(size / 2),
      child: avatarContent,
    );

    if (onTap != null) {
      avatarWidget = InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(size / 2),
        child: avatarWidget,
      );
    }

    if (showEditBadge) {
      avatarWidget = Stack(
        children: [
          avatarWidget,
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.all(6.0),
              decoration: BoxDecoration(
                color: isDark ? AppColors.darkPrimary : AppColors.primary,
                shape: BoxShape.circle,
                border: Border.fromBorderSide(
                  BorderSide(
                    color: isDark ? AppColors.darkSurface : AppColors.surface,
                    width: 2.0,
                  ),
                ),
              ),
              child: Icon(
                Icons.camera_alt,
                color: isDark ? AppColors.textPrimary : Colors.white,
                size: 14.0,
              ),
            ),
          ),
        ],
      );
    }

    return avatarWidget;
  }
}
