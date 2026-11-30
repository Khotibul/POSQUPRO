import 'package:flutter/material.dart';

/// Navigasi terpusat untuk aplikasi Android.
///
/// Menahan tap ganda dan navigasi bertumpuk dalam jeda singkat supaya satu
/// ketukan tidak membuka dua layar, tanpa mengubah alur back antar halaman.
class AppNavigator {
  static const Duration _debounce = Duration(milliseconds: 350);
  static DateTime _lastNavigation = DateTime.fromMillisecondsSinceEpoch(0);

  static Future<T?>? open<T>(BuildContext context, String route, {Object? arguments}) {
    final now = DateTime.now();
    if (now.difference(_lastNavigation) < _debounce) return null;
    _lastNavigation = now;

    return Navigator.pushNamed<T>(context, route, arguments: arguments);
  }

  static Future<T?>? replace<T>(BuildContext context, String route, {Object? arguments}) {
    _lastNavigation = DateTime.now();
    return Navigator.pushReplacementNamed<T, T>(context, route, arguments: arguments);
  }
}
