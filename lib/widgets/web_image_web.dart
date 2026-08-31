// ============================================================================
// lib/widgets/web_image_web.dart
//
// Web platform implementation of buildWebImage.
// Uses HTMLImageElement via HtmlElementView to bypass CanvasKit CORS block.
// ============================================================================

// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;
import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';

Widget buildWebImage(String url, {double? height, double? width, BoxFit? fit}) {
  final viewId = 'web-image-${url.hashCode}';

  // Register the element factory. platformViewRegistry lives in dart:ui_web
  // on modern Flutter (it was removed from dart:ui). Re-registering the same
  // viewId is a no-op, so calling this on every build is safe.
  ui_web.platformViewRegistry.registerViewFactory(
    viewId,
    (int viewId) {
      final element = html.ImageElement()
        ..src = url
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.objectFit = fit == BoxFit.contain ? 'contain' : 'cover';
      return element;
    },
  );

  return SizedBox(
    height: height,
    width: width,
    child: HtmlElementView(viewType: viewId),
  );
}
