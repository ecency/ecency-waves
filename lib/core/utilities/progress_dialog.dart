import 'package:flutter/material.dart';

/// A spinner shown over the screen while something loads, closed with [dismiss].
///
/// It keeps its own route and the navigator it was pushed on, never the dialog's context: the spinner can be gone
/// before [dismiss] (Android's back button closes it even with barrierDismissible false, or the screen was left),
/// and a pop then hit a context no longer in the tree (Sentry ECENCY-WAVES-5X), or closed the screen under it.
/// Removing its own route also leaves alone any screen opened above it meanwhile.
class ProgressDialog {
  final NavigatorState _navigator;
  final Route<void> _route;
  bool _open = true;

  ProgressDialog._(this._navigator, this._route);

  static ProgressDialog show(BuildContext context) {
    // the root navigator, as showDialog uses
    final NavigatorState navigator = Navigator.of(context, rootNavigator: true);
    final DialogRoute<void> route = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      // as showDialog picks it
      barrierColor: DialogTheme.of(context).barrierColor ?? Theme.of(context).dialogTheme.barrierColor ?? Colors.black54,
      themes: InheritedTheme.capture(from: context, to: navigator.context),
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
    final ProgressDialog dialog = ProgressDialog._(navigator, route);
    navigator.push(route).whenComplete(() => dialog._open = false);
    return dialog;
  }

  void dismiss() {
    if (!_open || !_navigator.mounted) return;
    _open = false;
    // on top: closed with its fade, as before; under another screen: taken out without touching that screen
    if (_route.isCurrent) {
      _navigator.pop();
    } else {
      _navigator.removeRoute(_route);
    }
  }
}
