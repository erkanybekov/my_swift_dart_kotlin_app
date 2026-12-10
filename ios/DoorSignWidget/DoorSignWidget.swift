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
        .contentMarginsDisabled()
    }
}

struct DoorSignEntry: TimelineEntry {
    let date: Date
    let sign: DoorSignState?
    let image: UIImage?
}

struct DoorSignProvider: TimelineProvider {
    func placeholder(in context: Context) -> DoorSignEntry {
        DoorSignEntry(date: .now, sign: nil, image: nil)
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
        let key = sign?.images[shape(for: context.family)]
        let image = key.flatMap { DoorSignStore.image(key: $0, maxPixelSize: maxPixelSize) }
        return DoorSignEntry(date: .now, sign: sign, image: image)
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

    var body: some View {
        content
            .containerBackground(for: .widget) { Color(red: 0.04, green: 0.12, blue: 0.23) }
            .widgetURL(tapURL)
    }

    @ViewBuilder
    private var content: some View {
        if let sign = entry.sign, let image = entry.image {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .accessibilityLabel(sign.title)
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
