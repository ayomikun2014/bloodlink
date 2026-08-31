// ============================================================================
// lib/widgets/app_scaffold.dart
//
// A custom Scaffold wrapper that extends standard Scaffold and automatically
// injects a subtle blood flow background overlay behind its body.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:bloodlink/widgets/app_background.dart';

/// A custom Scaffold that automatically wraps its body with [AppBackground].
class AppScaffold extends Scaffold {
  AppScaffold({
    super.key,
    super.appBar,
    required Widget body,
    super.floatingActionButton,
    super.floatingActionButtonLocation,
    super.floatingActionButtonAnimator,
    super.persistentFooterButtons,
    super.persistentFooterAlignment,
    super.drawer,
    super.onDrawerChanged,
    super.endDrawer,
    super.onEndDrawerChanged,
    super.bottomNavigationBar,
    super.bottomSheet,
    super.backgroundColor,
    super.resizeToAvoidBottomInset,
    super.primary = true,
    super.drawerDragStartBehavior,
    super.extendBody = false,
    super.extendBodyBehindAppBar = false,
    super.drawerScrimColor,
    super.drawerEdgeDragWidth,
    super.drawerEnableOpenDragGesture = true,
    super.endDrawerEnableOpenDragGesture = true,
    super.restorationId,
  }) : super(
          body: AppBackground(child: body),
        );
}
