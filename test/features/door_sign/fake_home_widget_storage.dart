import 'dart:async';
import 'dart:typed_data';

import 'package:my_swift_dart_kotlin_app/features/door_sign/home_widget/door_sign_widget_sync.dart';

/// In-memory [HomeWidgetStorage] that records what the widgets would see.
class FakeHomeWidgetStorage implements HomeWidgetStorage {
  final strings = <String, String>{};
  final pngs = <String, Uint8List>{};
  final tapController = StreamController<Uri>.broadcast();
  int refreshes = 0;

  @override
  Future<String?> readString(String key) async => strings[key];

  @override
  Future<void> writeString(String key, String value) async =>
      strings[key] = value;

  @override
  Future<void> writePng(String key, Uint8List bytes) async => pngs[key] = bytes;

  @override
  Future<void> refreshWidgets() async => refreshes++;

  @override
  Stream<Uri> taps() => tapController.stream;
}
