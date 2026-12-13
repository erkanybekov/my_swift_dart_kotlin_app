import Foundation
import ImageIO
import UIKit

/// The sign the app last hung on the home screen.
struct DoorSignState {
    let signId: String
    let title: String
    /// Storage key of the PNG for each shape: "square", "wide", "tall".
    let images: [String: String]
    /// The picture split into layers for the animated widget, if the app wrote them.
    let layers: Layers?

    struct Layers {
        /// Storage key of the sky, garland and drift for each shape.
        let scene: [String: String]
        /// Storage key of the board on a transparent square.
        let board: String
    }
}

/// Reads what the Flutter app writes through `home_widget`.
///
/// Mirrors `DoorSignWidgetContract` in Dart; change both sides together.
enum DoorSignStore {
    private static let stateKey = "door_sign_state"
    private static let schemaVersion = 1
    private static let appGroupId = Bundle.main.object(forInfoDictionaryKey: "AppGroupId") as? String ?? ""

    /// `nil` until the app writes a sign, or when the data has an unknown version.
    static func readState() -> DoorSignState? {
        guard
            let raw = UserDefaults(suiteName: appGroupId)?.string(forKey: stateKey),
            let json = try? JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any],
            json["version"] as? Int == schemaVersion,
            let sign = json["sign"] as? [String: Any],
            let signId = sign["id"] as? String,
            let title = sign["title"] as? String,
            let images = sign["images"] as? [String: String]
        else { return nil }
        // Optional: older app versions don't write the layers.
        var layers: DoorSignState.Layers?
        if let json = sign["layers"] as? [String: Any],
           let scene = json["scene"] as? [String: String],
           let board = json["board"] as? String {
            layers = DoorSignState.Layers(scene: scene, board: board)
        }
        return DoorSignState(signId: signId, title: title, images: images, layers: layers)
    }

    /// The PNG the app rendered, shrunk to `maxPixelSize`.
    ///
    /// WidgetKit refuses images much larger than the widget and keeps showing
    /// the previous picture, so never hand it the full-size file.
    static func image(key: String, maxPixelSize: CGFloat) -> UIImage? {
        // `home_widget` saves files to `<App Group container>/home_widget/<key>.png`.
        guard
            let url = FileManager.default
                .containerURL(forSecurityApplicationGroupIdentifier: appGroupId)?
                .appendingPathComponent("home_widget/\(key).png"),
            let source = CGImageSourceCreateWithURL(url as CFURL, nil)
        else { return nil }

        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ] as CFDictionary
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options).map { UIImage(cgImage: $0) }
    }
}
