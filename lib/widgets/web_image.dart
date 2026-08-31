// ============================================================================
// lib/widgets/web_image.dart
//
// Conditional exports to allow safe platform-specific image rendering
// on Web vs Mobile/Desktop. Prevents compilation failures due to dart:html.
// ============================================================================

export 'web_image_stub.dart'
    if (dart.library.js_util) 'web_image_web.dart';
