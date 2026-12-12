import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_swift_dart_kotlin_app/features/door_sign/door_sign.dart';
import 'package:my_swift_dart_kotlin_app/features/door_sign/home_widget/door_sign_widget_sync.dart';
import 'package:my_swift_dart_kotlin_app/main.dart';

import 'features/door_sign/fake_home_screen.dart';
import 'features/door_sign/fake_home_widget_storage.dart';

void main() {
  testWidgets('tapping a sign hangs it on the widget', (tester) async {
    reduceMotion(tester);
    FakeHomeScreen(tester);
    final storage = FakeHomeWidgetStorage();
    final sync = DoorSignWidgetSync(
      storage: storage,
      render: (_, _, _) async => Uint8List(0),
    );

    await tester.pumpWidget(DoorSignApp(sync: sync));
    await tester.pumpAndSettle();
    // First launch hangs the default sign.
    expect(await sync.current(), DoorSign.all.first);

    await tester.scrollUntilVisible(find.text('Asleep till January 2'), 100);
    await tester.tap(find.text('Asleep till January 2'));
    await tester.pumpAndSettle();

    expect(await sync.current(), DoorSign.byId('asleep'));
    expect(storage.refreshes, 2);
  });

  testWidgets('a widget tap selects its sign without writing it again', (
    tester,
  ) async {
    reduceMotion(tester);
    FakeHomeScreen(tester);
    final storage = FakeHomeWidgetStorage();
    await tester.pumpWidget(
      DoorSignApp(
        sync: DoorSignWidgetSync(
          storage: storage,
          render: (_, _, _) async => Uint8List(0),
        ),
      ),
    );
    await tester.pumpAndSettle();

    storage.tapController.add(Uri.parse('doorsign://sign?homeWidget&id=open'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(_checkOn('Come in! Happy New Year'), 100);
    expect(_checkOn('Come in! Happy New Year'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    // Only the first launch wrote to the widget.
    expect(storage.refreshes, 1);
  });

  testWidgets('a sign tapped during a slow first read stays selected', (
    tester,
  ) async {
    reduceMotion(tester);
    FakeHomeScreen(tester);
    final storage = FakeHomeWidgetStorage();
    final sync = DoorSignWidgetSync(
      storage: storage,
      render: (_, _, _) async => Uint8List(0),
    );
    await sync.hang(DoorSign.byId('gifts')!);
    storage.readGate = Completer<void>();

    await tester.pumpWidget(DoorSignApp(sync: sync));
    await tester.scrollUntilVisible(find.text('Asleep till January 2'), 100);
    await tester.tap(find.text('Asleep till January 2'));
    await tester.pump();
    // The first read finishes after the tap and returns the old sign.
    storage.readGate!.complete();
    await tester.pumpAndSettle();

    expect(_checkOn('Asleep till January 2'), findsOneWidget);
    expect(await sync.current(), DoorSign.byId('asleep'));
  });
}

/// The check mark in the list tile of the sign titled [title].
Finder _checkOn(String title) => find.descendant(
  of: find.widgetWithText(ListTile, title),
  matching: find.byIcon(Icons.check),
);
