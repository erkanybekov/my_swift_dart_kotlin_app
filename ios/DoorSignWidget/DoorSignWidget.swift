import SwiftUI
import WidgetKit

@main
struct DoorSignWidgetBundle: WidgetBundle {
    var body: some Widget { DoorSignWidget() }
}

struct DoorSignWidget: Widget {
    /// Same as `DoorSignWidgetContract.iOSKind` in Dart.
    static let kind = "DoorSignWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: DoorSignProvider()) { entry in
            DoorSignView(entry: entry)
        }
        .configurationDisplayName("Door sign")
        .description("The sign you hung in the app.")
        // .systemExtraLarge only shows up on iPad.
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
        .contentMarginsDisabledIfAvailable()
    }
}

struct DoorSignEntry: TimelineEntry {
    let date: Date
    let sign: DoorSignState?
    let image: UIImage?
    /// The layers for the animated widget: iOS 17+, when the app wrote them.
    var scene: UIImage? = nil
    var board: UIImage? = nil
    /// The widget gallery or a placeholder: show a sample sign, not the empty state.
    let isPreview: Bool
}

struct DoorSignProvider: TimelineProvider {
    func placeholder(in context: Context) -> DoorSignEntry {
        DoorSignEntry(date: .now, sign: nil, image: nil, isPreview: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (DoorSignEntry) -> Void) {
        completion(entry(in: context))
    }

    // The app reloads the widget after every write, so nothing is scheduled here.
    func getTimeline(in context: Context, completion: @escaping (Timeline<DoorSignEntry>) -> Void) {
        completion(Timeline(entries: [entry(in: context)], policy: .never))
    }

    private func entry(in context: Context) -> DoorSignEntry {
        let sign = DoorSignStore.readState()
        // Points to pixels at the largest screen scale.
        let maxPixelSize = max(context.displaySize.width, context.displaySize.height) * 3
        let shape = shape(for: context.family)
        let key = sign?.images[shape]
        let image = key.flatMap { DoorSignStore.image(key: $0, maxPixelSize: maxPixelSize) }
        var entry = DoorSignEntry(date: .now, sign: sign, image: image, isPreview: context.isPreview)
        if #available(iOS 17.0, *), let layers = sign?.layers {
            // The board's square is the widget's shorter side.
            let boardPixelSize = min(context.displaySize.width, context.displaySize.height) * 3
            entry.scene = layers.scene[shape].flatMap { DoorSignStore.image(key: $0, maxPixelSize: maxPixelSize) }
            entry.board = DoorSignStore.image(key: layers.board, maxPixelSize: boardPixelSize)
        }
        return entry
    }

    /// The `DoorSignShape` from Dart closest to the family's proportions.
    private func shape(for family: WidgetFamily) -> String {
        switch family {
        case .systemMedium, .systemExtraLarge: "wide"
        default: "square"
        }
    }
}

struct DoorSignView: View {
    let entry: DoorSignEntry
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Night sky behind the picture, the top color of the Dart painter.
    private static let night = Color(red: 0.04, green: 0.12, blue: 0.23)

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .widgetBackground(Self.night)
            .widgetURL(tapURL)
    }

    @ViewBuilder
    private var content: some View {
        if let sign = entry.sign, let image = entry.image {
            if #available(iOS 17.0, *), !reduceMotion, let scene = entry.scene, let board = entry.board {
                AnimatedDoorSignView(scene: scene, board: board)
                    .accessibilityElement()
                    .accessibilityLabel(sign.title)
            } else {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .accessibilityLabel(sign.title)
            }
        } else if entry.isPreview {
            DoorSignSampleView()
        } else {
            VStack(spacing: 6) {
                Text("🚪").font(.largeTitle)
                Text("Open the app to hang a sign")
                    .font(.caption)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
            }
            .padding()
        }
    }

    // `homeWidget` lets `HomeWidget.widgetClicked` in Dart recognize the URL.
    private var tapURL: URL? {
        var components = URLComponents(string: "doorsign://sign")
        components?.queryItems = [URLQueryItem(name: "homeWidget", value: nil)]
        if let sign = entry.sign {
            components?.queryItems?.append(URLQueryItem(name: "id", value: sign.signId))
        }
        return components?.url
    }
}

/// A native stand-in for the first sign, shown in the widget gallery until the
/// app has rendered a real picture. The real sign is only ever drawn in Dart.
struct DoorSignSampleView: View {
    /// `DoorSign.board` of the "tree" sign in Dart.
    private static let board = Color(red: 0.118, green: 0.478, blue: 0.275)

    var body: some View {
        VStack(spacing: 4) {
            Text("🎄").font(.title)
            Text("Decorating the tree")
                .font(.system(.footnote, design: .rounded).weight(.heavy))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Self.board))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.white.opacity(0.35), lineWidth: 1.5)
                .padding(4)
        )
        .padding(14)
    }
}

// The extension supports iOS 15. Two widget APIs it uses exist only from iOS 17.

private extension View {
    /// From iOS 17 the widget background must come from `containerBackground`.
    @ViewBuilder
    func widgetBackground(_ color: Color) -> some View {
        if #available(iOS 17.0, *) {
            containerBackground(for: .widget) { color }
        } else {
            background(color)
        }
    }
}

private extension WidgetConfiguration {
    /// Widgets before iOS 17 have no content margins to turn off.
    func contentMarginsDisabledIfAvailable() -> some WidgetConfiguration {
        if #available(iOS 17.0, *) {
            return contentMarginsDisabled()
        } else {
            return self
        }
    }
}
