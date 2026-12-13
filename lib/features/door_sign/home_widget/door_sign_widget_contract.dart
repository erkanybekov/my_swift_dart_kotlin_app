/// Data contract between the app and the native door sign widgets.
///
/// Change it only together with `ios/DoorSignWidget/DoorSignStore.swift`,
/// `ios/Runner/AppDelegate.swift`,
/// `android/app/src/main/kotlin/com/example/my_swift_dart_kotlin_app/MainActivity.kt`
/// and `android/app/src/main/kotlin/com/example/my_swift_dart_kotlin_app/widget/DoorSignWidgetProvider.kt`.
abstract final class DoorSignWidgetContract {
  /// Our own method channel, see `DoorSignHomeScreen`.
  static const homeScreenChannel = 'door_sign/home_screen';

  /// Storage key of the JSON document below.
  static const stateKey = 'door_sign_state';

  /// Widgets treat any other version as missing data.
  static const schemaVersion = 1;

  /// App Group shared with the iOS widget extension: `APP_GROUP_ID` in both
  /// Xcode targets. Android has no App Group.
  static const iOSAppGroupId = 'group.com.example.mySwiftDartKotlinApp';

  /// WidgetKit `kind` of the iOS widget.
  static const iOSKind = 'DoorSignWidget';

  /// Fully qualified provider class, see `AndroidManifest.xml`.
  static const androidProvider =
      'com.example.my_swift_dart_kotlin_app.widget.DoorSignWidgetProvider';
}

/// The JSON document the app writes and both widgets read:
///
/// ```json
/// {
///   "version": 1,
///   "sign": {
///     "id": "tree",
///     "title": "Decorating the tree",
///     "images": {
///       "square": "door_sign_tree_square",
///       "wide": "door_sign_tree_wide",
///       "tall": "door_sign_tree_tall"
///     },
///     "updatedAt": 1767225600000
///   }
/// }
/// ```
///
/// `images` maps a `DoorSignShape` name to a storage key, whose value is the
/// absolute path of that PNG. Each widget picks the shape closest to its own.
///
/// `layers` is optional: the animated widgets draw them on top of each other.
/// Android 16+ moves the snow tile and the board; iOS 17+ uses the scene and
/// the board and draws its own flakes (see `AnimatedDoorSign.swift`).
///
/// ```json
/// "layers": {
///   "scene": {"square": "door_sign_scene_square", "wide": "...", "tall": "..."},
///   "snow": "door_sign_snow",
///   "board": "door_sign_tree_board"
/// }
/// ```
class DoorSignWidgetState {
  const DoorSignWidgetState({
    required this.signId,
    required this.title,
    required this.images,
    required this.updatedAt,
    this.layers,
  });

  final String signId;
  final String title;
  final Map<String, String> images;
  final DateTime updatedAt;
  final DoorSignWidgetLayers? layers;

  Map<String, Object?> toJson() => {
    'version': DoorSignWidgetContract.schemaVersion,
    'sign': {
      'id': signId,
      'title': title,
      'images': images,
      'updatedAt': updatedAt.millisecondsSinceEpoch,
      if (layers case final layers?)
        'layers': {
          'scene': layers.scene,
          'snow': layers.snow,
          'board': layers.board,
        },
    },
  };

  /// Returns `null` for a missing document or an unknown version.
  static DoorSignWidgetState? fromJson(Object? json) {
    if (json case {
      'version': DoorSignWidgetContract.schemaVersion,
      'sign': {
        'id': final String signId,
        'title': final String title,
        'images': final Map<String, Object?> images,
        'updatedAt': final int updatedAt,
      },
    }) {
      return DoorSignWidgetState(
        signId: signId,
        title: title,
        images: _strings(images),
        updatedAt: .fromMillisecondsSinceEpoch(updatedAt),
        layers: switch (json) {
          {
            'sign': {
              'layers': {
                'scene': final Map<String, Object?> scene,
                'snow': final String snow,
                'board': final String board,
              },
            },
          } =>
            DoorSignWidgetLayers(
              scene: _strings(scene),
              snow: snow,
              board: board,
            ),
          _ => null,
        },
      );
    }
    return null;
  }

  static Map<String, String> _strings(Map<String, Object?> map) => {
    for (final MapEntry(:key, :value) in map.entries)
      if (value is String) key: value,
  };
}

/// Storage keys of the separate picture layers for the animated widget.
class DoorSignWidgetLayers {
  const DoorSignWidgetLayers({
    required this.scene,
    required this.snow,
    required this.board,
  });

  /// `DoorSignShape` name to the key of the `DoorSignLayer.scene` PNG.
  final Map<String, String> scene;

  /// Key of the square `DoorSignLayer.snow` tile.
  final String snow;

  /// Key of the square `DoorSignLayer.board` PNG.
  final String board;
}
