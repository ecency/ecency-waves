import 'package:flutter/material.dart';

/// A spinner shown over the screen while something loads, closed with [dismiss].
///
/// It keeps the navigator it was pushed on and whether it is still open, never the dialog's own context: the
/// spinner can be gone before [dismiss] (Android's back button closes it even with barrierDismissible false, or the
/// screen was left), and a pop then would hit a context no longer in the tree, or close the screen under it
/// (Sentry ECENCY-WAVES-5X).
class ProgressDialog {
  final NavigatorState _navigator;
  bool _open = true;

  ProgressDialog._(this._navigator);

  static ProgressDialog show(BuildContext context) {
    // showDialog pushes on the root navigator
    final ProgressDialog dialog = ProgressDialog._(Navigator.of(context, rootNavigator: true));
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    ).whenComplete(() => dialog._open = false);
    return dialog;
  }

  void dismiss() {
    if (!_open || !_navigator.mounted) return;
    _open = false;
    _navigator.pop();
  }
}
