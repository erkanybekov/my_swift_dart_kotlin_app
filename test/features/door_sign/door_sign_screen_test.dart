import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_swift_dart_kotlin_app/features/door_sign/door_sign_painter.dart';
import 'package:my_swift_dart_kotlin_app/features/door_sign/home_widget/door_sign_widget_sync.dart';
import 'package:my_swift_dart_kotlin_app/main.dart';

import 'fake_home_screen.dart';
import 'fake_home_widget_storage.dart';

DoorSignApp _app() => DoorSignApp(
  sync: DoorSignWidgetSync(
    storage: FakeHomeWidgetStorage(),
    render: (_, _, _) async => Uint8List(0),
  ),
);

DoorSignPainter _preview(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((paint) => paint.painter)
    .whereType<DoorSignPainter>()
    .single;

void main() {
  group('home screen channel', () {
    testWidgets('Android: adds the widget, then shows it is hanging', (
      tester,
    ) async {
      reduceMotion(tester);
      final homeScreen = FakeHomeScreen(tester, canRequestPin: true);
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Add to home screen'));
      expect(homeScreen.pinRequests, 1);

      // The user accepts the launcher's dialog and comes back to the app.
      homeScreen.pinned = true;
      tester.binding.handleAppLifecycleStateChanged(.inactive);
      tester.binding.handleAppLifecycleStateChanged(.resumed);
      await tester.pumpAndSettle();

      expect(find.text('Hanging on your home screen'), findsOneWidget);
      expect(find.text('Add to home screen'), findsNothing);
    });

    testWidgets('iOS: explains how to add the widget', (tester) async {
      reduceMotion(tester);
      FakeHomeScreen(tester);
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();

      expect(
        find.text('Long-press your home screen and add the Door sign widget'),
        findsOneWidget,
      );
    });
  });

  testWidgets('a newly hung sign swings on its nail, then hangs still', (
    tester,
  ) async {
    FakeHomeScreen(tester);
    await tester.pumpWidget(_app());
    await tester.pump();
    expect(_preview(tester).swing, 0);

    await tester.scrollUntilVisible(find.text('Asleep till January 2'), 100);
    await tester.tap(find.text('Asleep till January 2'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(_preview(tester).swing, isNot(0));

    await tester.pump(const Duration(seconds: 10));
    expect(_preview(tester).swing.abs(), lessThan(0.005));
  });
}
