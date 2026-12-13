import SwiftUI
import WidgetKit

/// The door sign with falling snow: iOS 17+, when the app wrote the layers.
///
/// WidgetKit has no public API for an animation loop. The one thing it keeps
/// turning on its own is a clock hand, so the snow sits on the rim of a huge wheel
/// that turns like one. Its center is far to the left of the widget, and
/// through the widget's small window the rim moves almost straight down.
///
/// The sky and the board are Dart's layers, like on Android. Only the flakes
/// are drawn here: they have to cover the whole rim, and a picture that big
/// would break WidgetKit's image size limit.
@available(iOS 17.0, *)
struct AnimatedDoorSignView: View {
    let scene: UIImage
    let board: UIImage

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            // Like the Dart painter: the board's square is the shorter side, centered.
            let side = min(size.width, size.height)
            ZStack {
                Image(uiImage: scene)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size.width, height: size.height)
                ForEach(SnowWheel.wheels, id: \.self) { wheel in
                    wheel.view(in: size)
                }
                Image(uiImage: board)
                    .resizable()
                    .frame(width: side, height: side)
            }
            .frame(width: size.width, height: size.height)
            .clipped()
        }
    }
}

/// Flakes of one size range on the rim of a wheel that turns like a clock hand.
@available(iOS 17.0, *)
private struct SnowWheel: Hashable {
    /// Flake radius at a 300-point board, as in the Dart painter.
    let radii: ClosedRange<Double>
    /// How many widget sides the rim moves per second. Bigger flakes are
    /// closer, so they fall twice as fast, like in the app.
    let sidesPerSecond: Double
    let seed: UInt64

    static let wheels = [
        SnowWheel(radii: 0.8...1.7, sidesPerSecond: 1 / 12, seed: 2027),
        SnowWheel(radii: 1.7...2.6, sidesPerSecond: 1 / 6, seed: 2028),
    ]

    /// The wheel's radius in widget sides. Bigger means straighter paths and
    /// more flakes: at 3, a flake drifts about 1/24 of a side sideways while
    /// it crosses the widget.
    private static let wheelSides = 3.0
    /// Flakes per side x side, as in the Dart painter (45 of both sizes).
    private static let density = 22.5
    private static let snow = Color(red: 0.957, green: 0.973, blue: 1)

    func view(in size: CGSize) -> some View {
        let side = min(size.width, size.height)
        let radius = side * Self.wheelSides
        // The widget's center sits on the rim, at three o'clock, where a
        // clockwise turn moves the rim straight down.
        let center = CGPoint(x: size.width / 2 - radius, y: size.height / 2)
        let margin = side * 0.1
        let inner = radius - size.width / 2 - margin
        let outer = radius + size.width / 2 + margin
        let flakes = Self.flakes(
            count: Int(Self.density * .pi * (outer * outer - inner * inner) / (side * side)),
            between: inner...outer,
            scale: side / 300,
            seed: seed,
            radii: radii
        )
        let period = 2 * .pi * Self.wheelSides / sidesPerSecond

        return ZStack {
            // A few opacity levels instead of one per flake: each level is one shape.
            ForEach(Array(flakes.enumerated()), id: \.offset) { level, circles in
                FlakeShape(circles: circles, center: CGPoint(x: outer, y: outer))
                    .fill(Self.snow.opacity(0.45 + 0.15 * Double(level)))
            }
        }
        .frame(width: outer * 2, height: outer * 2)
        // The variant with an explicit publisher: on iOS 27 the simpler
        // `_clockHandRotationEffect(_:in:anchor:)` leaves the view standing still.
        ._clockHandRotationEffect(
            .custom(period),
            publisher: DatePublisher(fps: 30, name: "DoorSignSnow"),
            anchor: .center,
            ticksPerRotation: nil,
            rotationPeriod: nil
        )
        .position(center)
    }

    /// Flakes spread evenly over the ring between the two distances from the
    /// wheel's center, grouped into three opacity levels. A fixed seed keeps
    /// them in place between redraws.
    private static func flakes(
        count: Int,
        between distances: ClosedRange<CGFloat>,
        scale: CGFloat,
        seed: UInt64,
        radii: ClosedRange<Double>
    ) -> [[Flake]] {
        var random = SplitMix64(seed: seed)
        var levels: [[Flake]] = [[], [], []]
        let inner2 = distances.lowerBound * distances.lowerBound
        let outer2 = distances.upperBound * distances.upperBound
        for _ in 0..<count {
            let angle = random.next() * 2 * .pi
            let distance = (inner2 + random.next() * (outer2 - inner2)).squareRoot()
            let radius = (radii.lowerBound + random.next() * (radii.upperBound - radii.lowerBound)) * scale
            levels[Int(random.next() * 3)].append(Flake(angle: angle, distance: distance, radius: radius))
        }
        return levels
    }
}

private struct Flake {
    let angle: Double
    let distance: CGFloat
    let radius: CGFloat
}

private struct FlakeShape: Shape {
    let circles: [Flake]
    let center: CGPoint

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for flake in circles {
            let x = center.x + flake.distance * cos(flake.angle)
            let y = center.y + flake.distance * sin(flake.angle)
            path.addEllipse(in: CGRect(
                x: x - flake.radius,
                y: y - flake.radius,
                width: flake.radius * 2,
                height: flake.radius * 2
            ))
        }
        return path
    }
}

/// A tiny seeded generator: the same flakes on every redraw.
private struct SplitMix64 {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    /// A number in 0..<1.
    mutating func next() -> Double {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z ^= z >> 31
        return Double(z >> 11) / Double(1 << 53)
    }
}
