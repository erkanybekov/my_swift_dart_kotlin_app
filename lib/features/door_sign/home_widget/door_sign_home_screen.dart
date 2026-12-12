import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'door_sign_widget_contract.dart';

/// Whether the widget is on the home screen, and whether the app may add it.
typedef HomeScreenStatus = ({bool pinned, bool canRequestPin});

/// Asks the OS about the door sign widget on the home screen.
///
/// A hand-written method channel, no plugin: the Kotlin side is in
/// `MainActivity.kt`, the Swift side in `AppDelegate.swift`. The method names
/// `status` and `requestPin` must match on all three sides.
class DoorSignHomeScreen {
  const DoorSignHomeScreen();

  static const _channel = MethodChannel(
    DoorSignWidgetContract.homeScreenChannel,
  );

  static bool get _isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == .iOS || defaultTargetPlatform == .android);

  /// `null` on platforms without home screen widgets.
  Future<HomeScreenStatus?> status() async {
    if (!_isSupported) return null;
    final status = await _channel.invokeMapMethod<String, bool>('status');
    return (
      pinned: status?['pinned'] ?? false,
      canRequestPin: status?['canRequestPin'] ?? false,
    );
  }

  /// Shows the launcher's "Add widget" dialog. Android 8+ only: returns
  /// `false` where the launcher can't add widgets for an app.
  Future<bool> requestPin() async {
    if (!_isSupported) return false;
    return await _channel.invokeMethod<bool>('requestPin') ?? false;
  }
}
