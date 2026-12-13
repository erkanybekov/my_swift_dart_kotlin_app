import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import '../door_sign.dart';
import '../door_sign_painter.dart';
import 'door_sign_widget_contract.dart';

/// The shared storage both widgets read. An interface, so tests can fake it.
abstract interface class HomeWidgetStorage {
  Future<String?> readString(String key);
  Future<void> writeString(String key, String value);
  Future<void> writePng(String key, Uint8List bytes);
  Future<void> refreshWidgets();

  /// Widget taps: the URL that launched the app, then taps while it runs.
  Stream<Uri> taps();
}

/// [HomeWidgetStorage] backed by the `home_widget` plugin.
final class HomeWidgetPluginStorage implements HomeWidgetStorage {
  const HomeWidgetPluginStorage();

  // Passed to every call instead of `HomeWidget.setAppGroupId` once at
  // startup, so no call depends on startup order. Android ignores it.
  static const _group = DoorSignWidgetContract.iOSAppGroupId;

  static bool get _isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == .iOS || defaultTargetPlatform == .android);

  @override
  Future<String?> readString(String key) async {
    if (!_isSupported) return null;
    return HomeWidget.getWidgetData<String>(key, appGroupId: _group);
  }

  @override
  Future<void> writeString(String key, String value) async {
    if (!_isSupported) return;
    await HomeWidget.saveWidgetData<String>(key, value, appGroupId: _group);
  }

  @override
  Future<void> writePng(String key, Uint8List bytes) async {
    if (!_isSupported) return;
    await HomeWidget.saveFile(key, bytes, extension: 'png', appGroupId: _group);
  }

  @override
  Future<void> refreshWidgets() async {
    if (!_isSupported) return;
    await HomeWidget.updateWidget(
      iOSName: DoorSignWidgetContract.iOSKind,
      qualifiedAndroidName: DoorSignWidgetContract.androidProvider,
    );
  }

  @override
  Stream<Uri> taps() async* {
    if (!_isSupported) return;
    final launch = await HomeWidget.initiallyLaunchedFromHomeWidget();
    if (launch != null) yield launch;
    yield* HomeWidget.widgetClicked.where((uri) => uri != null).cast<Uri>();
  }
}

/// Keeps the home screen widgets in step with the sign chosen in the app.
///
/// The app owns the data: the widgets never compute anything, they only show
/// the PNG and title written here.
final class DoorSignWidgetSync {
  DoorSignWidgetSync({
    this.storage = const HomeWidgetPluginStorage(),
    this.render = _render,
    bool? writeLayers,
  }) : writeLayers =
           writeLayers ??
           (defaultTargetPlatform == .android || defaultTargetPlatform == .iOS);

  final HomeWidgetStorage storage;
  final Future<Uint8List> Function(
    DoorSign sign,
    DoorSignShape shape,
    DoorSignLayer layer,
  )
  render;

  /// Whether to also write the separate layers for the animated widgets:
  /// Android 16+ moves the snow and the board, iOS 17+ only the snow.
  final bool writeLayers;

  static Future<Uint8List> _render(
    DoorSign sign,
    DoorSignShape shape,
    DoorSignLayer layer,
  ) => renderDoorSignPng(sign, shape, layer: layer);

  Future<void> _queue = Future<void>.value();

  /// The sign currently on the home screen, or `null` if none was hung yet.
  Future<DoorSign?> current() async {
    final raw = await storage.readString(DoorSignWidgetContract.stateKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      return DoorSign.byId(
        DoorSignWidgetState.fromJson(jsonDecode(raw))?.signId,
      );
    } on FormatException {
      return null;
    }
  }

  /// Renders [sign] in every shape, saves it with the JSON state and redraws
  /// the widgets.
  ///
  /// Writes run one at a time. Without the queue, two quick taps could finish
  /// out of order and leave the older sign on the home screen.
  Future<void> hang(DoorSign sign) => _enqueue(() async {
    Future<String> write(
      String key,
      DoorSignShape shape,
      DoorSignLayer layer,
    ) async {
      await storage.writePng(key, await render(sign, shape, layer));
      return key;
    }

    final images = {
      for (final shape in DoorSignShape.values)
        shape.name: await write(
          'door_sign_${sign.id}_${shape.name}',
          shape,
          .all,
        ),
    };
    final layers = writeLayers
        ? DoorSignWidgetLayers(
            scene: {
              for (final shape in DoorSignShape.values)
                shape.name: await write(
                  'door_sign_scene_${shape.name}',
                  shape,
                  .scene,
                ),
            },
            snow: await write('door_sign_snow', .square, .snow),
            board: await write('door_sign_${sign.id}_board', .square, .board),
          )
        : null;
    final state = DoorSignWidgetState(
      signId: sign.id,
      title: sign.title,
      images: images,
      updatedAt: .now(),
      layers: layers,
    );
    await storage.writeString(
      DoorSignWidgetContract.stateKey,
      jsonEncode(state.toJson()),
    );
    await storage.refreshWidgets();
  });

  /// Signs whose widget the user tapped.
  Stream<DoorSign> taps() => storage
      .taps()
      .map((uri) => DoorSign.byId(uri.queryParameters['id']))
      .where((sign) => sign != null)
      .cast<DoorSign>();

  Future<void> _enqueue(Future<void> Function() write) {
    final result = _queue.then((_) => write());
    // A failed write must not block the ones after it.
    _queue = result.catchError((Object _) {});
    return result;
  }
}
