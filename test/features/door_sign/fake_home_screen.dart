import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_swift_dart_kotlin_app/features/door_sign/home_widget/door_sign_widget_contract.dart';

/// Answers the `door_sign/home_screen` method channel the way a phone would,
/// so tests also check the channel and method names.
class FakeHomeScreen {
  FakeHomeScreen(
    this.tester, {
    this.pinned = false,
    this.canRequestPin = false,
  }) {
    _messenger.setMockMethodCallHandler(_channel, _handle);
    addTearDown(() => _messenger.setMockMethodCallHandler(_channel, null));
  }

  static const _channel = MethodChannel(
    DoorSignWidgetContract.homeScreenChannel,
  );

  final WidgetTester tester;
  bool pinned;
  final bool canRequestPin;
  int pinRequests = 0;

  TestDefaultBinaryMessenger get _messenger =>
      tester.binding.defaultBinaryMessenger;

  Future<Object?> _handle(MethodCall call) async {
    switch (call.method) {
      case 'status':
        return {'pinned': pinned, 'canRequestPin': canRequestPin};
      case 'requestPin':
        pinRequests++;
        return canRequestPin;
    }
    throw MissingPluginException(call.method);
  }
}

/// Turns on the system "reduce motion" setting. Without it the falling snow
/// never stops and `pumpAndSettle` times out.
void reduceMotion(WidgetTester tester) {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}
