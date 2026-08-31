// ============================================================================
// lib/widgets/state_builder.dart
//
// A state-bound layout manager matching ViewState changes.
// Displays spinners, error pages, empty overlays, or standard children lists.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/widgets/app_loader.dart';
import 'package:bloodlink/widgets/empty_state.dart';

/// Evaluates ViewState and maps it to consistent subviews.
class StateBuilder extends StatelessWidget {
  final ViewState state;
  final String? errorMessage;
  final bool isEmpty;
  final Widget emptyWidget;
  final WidgetBuilder builder;
  final VoidCallback? onRetry;
  final Widget? loadingWidget;

  const StateBuilder({
    super.key,
    required this.state,
    required this.isEmpty,
    required this.emptyWidget,
    required this.builder,
    this.errorMessage,
    this.onRetry,
    this.loadingWidget,
  });

  @override
  Widget build(BuildContext context) {
    switch (state) {
      case ViewState.loading:
        return loadingWidget ?? const Center(child: ShimmerList());
      case ViewState.error:
        return EmptyState.error(
          errorMessage,
          onRetry ?? () {},
        );
      case ViewState.success:
      case ViewState.idle:
        if (isEmpty) {
          return emptyWidget;
        }
        return builder(context);
    }
  }
}
