// ============================================================================
// lib/core/utils/form_scroll.dart
//
// Scrolls a long form to its first invalid field.
//
// WHY THIS EXISTS:
//   Flutter's Form.validate() marks every field's error text but does not move
//   the viewport. On a form taller than the screen — the staff registration
//   form is roughly two screens — someone tapping "Register" at the bottom sees
//   nothing happen at all: the button does not advance, and the reason is a red
//   line several hundred pixels above the fold. They have to guess to scroll up.
//
// HOW IT FINDS THE ERROR:
//   By walking the element subtree under each field's key looking for a
//   FormFieldState with hasError set, rather than by re-running the validators.
//   Re-running them would mean maintaining a second copy of every validation
//   rule that could silently drift from the real one. This works for anything
//   built on FormField — AppTextField, AppDropdownField, raw TextFormField.
// ============================================================================

import 'package:flutter/material.dart';

/// True when the widget subtree under [key] contains a form field currently
/// showing a validation error.
bool hasFieldError(GlobalKey key) {
  final context = key.currentContext;
  if (context is! Element) return false;

  var found = false;
  void visit(Element element) {
    if (found) return;
    if (element is StatefulElement) {
      final state = element.state;
      if (state is FormFieldState && state.hasError) {
        found = true;
        return;
      }
    }
    element.visitChildren(visit);
  }

  context.visitChildren(visit);
  return found;
}

/// Scrolls the first field in [orderedKeys] that is showing a validation error
/// into view.
///
/// [orderedKeys] must be in the order the fields appear on screen, so the user
/// is taken to the *topmost* problem rather than an arbitrary one.
///
/// [extraTargets] handles inputs that are not FormFields and therefore cannot
/// report their own error state — a blood-group selector or a date picker whose
/// "required" rule is enforced with a manual null check. Each entry pairs a key
/// with whether that input is currently invalid; they are considered in order
/// alongside [orderedKeys].
///
/// Does nothing when no field is in error, or when the form is not laid out.
void scrollToFirstError(
  List<GlobalKey> orderedKeys, {
  Map<GlobalKey, bool> extraTargets = const {},
}) {
  for (final key in orderedKeys) {
    final isInvalid = extraTargets.containsKey(key)
        ? extraTargets[key]!
        : hasFieldError(key);
    if (!isInvalid) continue;

    final context = key.currentContext;
    if (context == null) return;

    Scrollable.ensureVisible(
      context,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOut,
      // Leaves a little headroom above the field so its label and the red
      // error text underneath are both visible, rather than the field landing
      // flush against the top edge.
      alignment: 0.15,
    );
    return;
  }
}
