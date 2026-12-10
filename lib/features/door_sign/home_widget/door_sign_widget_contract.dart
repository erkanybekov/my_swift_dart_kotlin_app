/// Data contract between the app and the native door sign widgets.
///
/// Change it only together with `ios/DoorSignWidget/DoorSignStore.swift` and
/// `android/app/src/main/kotlin/com/example/my_swift_dart_kotlin_app/widget/DoorSignWidgetProvider.kt`.
abstract final class DoorSignWidgetContract {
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
class DoorSignWidgetState {
  const DoorSignWidgetState({
    required this.signId,
    required this.title,
    required this.images,
    required this.updatedAt,
  });

  final String signId;
  final String title;
  final Map<String, String> images;
  final DateTime updatedAt;

  Map<String, Object?> toJson() => {
    'version': DoorSignWidgetContract.schemaVersion,
    'sign': {
      'id': signId,
      'title': title,
      'images': images,
      'updatedAt': updatedAt.millisecondsSinceEpoch,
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
        images: {
          for (final MapEntry(:key, :value) in images.entries)
            if (value is String) key: value,
        },
        updatedAt: .fromMillisecondsSinceEpoch(updatedAt),
      );
    }
    return null;
  }
}
