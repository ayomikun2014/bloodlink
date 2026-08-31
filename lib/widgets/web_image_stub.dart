// ============================================================================
// lib/widgets/web_image_stub.dart
//
// Mobile/Desktop fallback implementation of buildWebImage.
// Uses the standard Image.network widget.
// ============================================================================

import 'package:flutter/material.dart';

Widget buildWebImage(String url, {double? height, double? width, BoxFit? fit}) {
  return Image.network(
    url,
    height: height,
    width: width,
    fit: fit ?? BoxFit.cover,
  );
}
