import 'package:flutter/material.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<ScaffoldMessengerState> globalMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

void safeShowGlobalSnackBar(
  String message, {
  Duration duration = const Duration(seconds: 3),
}) {
  try {
    final messenger = globalMessengerKey.currentState;
    if (messenger != null && messenger.mounted) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(message),
            behavior: SnackBarBehavior.floating,
            duration: duration,
          ),
        );
    }
  } catch (e) {
    debugPrint("safeShowGlobalSnackBar safely handled error: $e");
  }
}
