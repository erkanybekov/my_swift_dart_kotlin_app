<!--
DRAFT for Medium. Before publishing:

1. Done: all 10 mistakes come from the QR recipe
   (~/Downloads/flutter_home_screen_widgets_recipe.md): its Troubleshooting
   table (Cycle inside Runner, App Group mismatch, image too large,
   extension version, privacy manifest, qualifiedAndroidName, request code),
   1.2 (profiles invalid), 5.3 (concurrent writes) and 8.1 (export fails
   without the widget profile).
2. Decided: the company is not named, and since 2026-12-13 neither the app
   name ("My QR") nor the company's reel link appears (the reel would show
   who it is). No "I can't share that code": the demo is introduced as the
   same architecture in open source. QR widget took two days. The repo link is in the last section.
3. Screenshots in docs/article/screenshots/: ios-app.png,
   ios-widget-tree.png, ios-widget-asleep.png, ios-opened-from-widget.png,
   ios-widget-stale.png (the too-large experiment), ios-widget-large-medium.png,
   android-app.png, android-app-swing.png, android-widget-wide.png,
   android-widget-animated.gif (Step 8, for Medium; .mp4 is the source and
   .png a still frame), plus the raw logs ios-cycle-error.txt and
   ios-image-too-large.txt.
   Still missing: a GIF of the sign swinging in the app.
4. Step 8 uses Remote Compose 1.0.0-alpha14 through a restricted API. Check
   the versions and whether a public API shipped right before publishing.
5. The first version (slug the-widget-i-didnt-write) was deleted from Medium
   on 2026-12-13. When republishing: set "Customize story link" BEFORE the
   first publish, pick a language for every code block in Medium's editor,
   and check that no code block got split. The review this version follows
   is ~/Downloads/Ревью статьи «The Widget I Didn't Write».md (variant A:
   no AI storyline).

6. Step 9 (iOS snow) uses WidgetKit's undocumented `_clockHandRotationEffect`
   through a patched interface (ios/DoorSignWidget/expose_clock_hand.sh).
   Recheck on the current iOS right before publishing; the GIF is
   screenshots/ios-widget-animated.gif (600 px, 10 s, seamless loop, the
   same "Decorating the tree" sign as the Android GIF; .mp4 is the
   full-screen source).

Images: each `<!-- image: path | caption: ... -->` line becomes an image in
the Medium version.
-->

# Flutter Home Screen Widgets on iOS and Android: 11 Mistakes I Made Shipping One

#### A payment QR widget at work, rebuilt as a door sign in Dart, Swift and Kotlin

At work I shipped a home screen widget for a payment app: it shows a payment
QR on the iPhone and Android home screen without opening the app. The widget
itself is a few hundred lines. The work around it took two days: a data
contract in three languages, a second signed iOS target, new provisioning
profiles and a CI pipeline that had to sign two bundles.

Here is the same architecture as a small open-source demo, just more
seasonal: a **door sign** for your home screen. You pick a sign in the app
("Decorating the tree", "Wrapping gifts. Don't peek!", "Asleep till
January 2"), and it hangs on the home screen of your iPhone and your Android
phone. Tap it, and the app opens.

<!-- image: screenshots/android-widget-animated.gif | caption: The door sign on an Android 16 home screen. Dart painted every pixel; the system moves them. -->

<!-- image: screenshots/ios-widget-animated.gif | caption: The same sign on an iPhone with iOS 27. Here only the snow moves, and only through a hack (Step 9). -->

The demo is deliberately tiny, so the pattern and the mistakes are what you
see. Everything is Flutter for the app, Swift for WidgetKit and Kotlin for the
Android App Widget, glued together by
[`home_widget`](https://pub.dev/packages/home_widget) and one method channel
of our own. Below is the architecture, then every mistake I made shipping it,
each with its symptom, cause and fix, and a cheat sheet at the end.

## The pattern in one picture

```text
Flutter app (Dart)
  you pick a sign
  Dart paints a PNG (same painter as the preview)
      |
      | home_widget writes JSON + PNG
      v
Shared storage
  iOS: App Group (UserDefaults + files)
  Android: SharedPreferences + app files
      |
      | updateWidget(): redraw now
      v
Native widget
  iOS: WidgetKit extension
  Android: AppWidgetProvider
  reads the JSON, shows the PNG
      |
      | tap: doorsign://sign?id=tree
      v
The app opens on that sign
```

Four rules shape everything:

1. **The app owns the data.** The widget never fetches, computes or decides
   anything. It shows what the app wrote.
2. **Dart draws the picture.** One `CustomPainter` paints the sign for the app
   preview and for the widget PNG. Swift and Kotlin only show an image.
3. **One versioned contract, three readers.** Dart writes a small JSON document;
   Swift and Kotlin parse it. An unknown version means "no data", never a crash.
4. **No scheduled refresh.** iOS uses `.never`, Android uses
   `updatePeriodMillis="0"`. The widget redraws only when the app writes.

## Step 1. Paint the sign once, in Dart

The sign is a `CustomPainter`: a night sky, a garland, a board with snow on
top, an emoji and a title. The app shows it with `CustomPaint`; for the widget,
the same painter draws into a `PictureRecorder`.

Widgets aren't all square. A small iOS widget is, a medium one is twice as
wide, and an Android widget can be resized to almost anything. So the painter
keeps the board in a fixed 300 x 300 design square in the middle and stretches
the sky, snow and garland to fill the rest, and the app renders three shapes:

```dart
enum DoorSignShape {
  square(Size(300, 300)),
  wide(Size(600, 300)),
  tall(Size(300, 600));

  const DoorSignShape(this.size);
  final Size size;
}

Future<Uint8List> renderDoorSignPng(
  DoorSign sign,
  DoorSignShape shape, {
  double pixelRatio = 3,
}) async {
  final size = shape.size * pixelRatio; // square: 900 x 900 px
  final recorder = ui.PictureRecorder();
  DoorSignPainter(sign).paint(Canvas(recorder), size);
  final picture = recorder.endRecording();
  final image = await picture.toImage(size.width.round(), size.height.round());
  try {
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    return bytes!.buffer.asUint8List();
  } finally {
    image.dispose();
    picture.dispose();
  }
}
```

No screenshot package, no off-screen widget tree, and no chance that the iOS
and Android widgets draw the sign slightly differently. In the QR widget this
mattered even more: a QR drawn three times by three libraries is three chances
to get a module wrong.

### Motion lives in the app, the widget gets the still frame

A classic home screen widget can't run an animation loop. WidgetKit renders
your view once and archives it. Since iOS 17 it animates changes: a new
timeline entry or a tap on a button in an interactive widget plays a short
SwiftUI transition, and timer text ticks on its own. Android's `RemoteViews`
are a static layout too.

Android 16 changes that: a widget can carry its own animation, and the system
plays it without waking the app (Step 8). iOS has no public API for it; Step 9
makes the snow fall anyway, through a hack.

So the motion goes first where it runs everywhere, the app, and it costs the
painter two numbers:

```dart
const DoorSignPainter(this.sign, {this.swing = 0, this.snowfall = 0});
```

`swing` rotates the board around its nail; `snowfall` moves every flake down
by a share of the sky, with bigger flakes falling twice as fast so the snow
has depth. In the app, a spring drives the swing whenever you hang a new sign,
and a 12-second looping controller drives the snow:

```dart
static final _spring = SpringDescription.withDampingRatio(
  mass: 1,
  stiffness: 30,
  ratio: 0.15, // lightly damped: a few swings, then still
);

// When a new sign is hung, it starts slightly tilted and swings back to rest.
_swing.animateWith(SpringSimulation(_spring, 0.3, 0, 0));

// Every frame:
ListenableBuilder(
  listenable: Listenable.merge([_swing, _snowfall]),
  builder: (context, _) => CustomPaint(
    painter: DoorSignPainter(sign, swing: _swing.value, snowfall: _snowfall.value),
  ),
)
```

The widget PNG is `DoorSignPainter(sign)`: both numbers at zero. The app also
checks `MediaQuery.disableAnimationsOf(context)` and keeps everything still
when the user turned on Reduce Motion.

<!-- image: screenshots/android-app-swing.png | caption: Hang a new sign and it swings on its nail, while the snow keeps falling. -->
<!-- TODO: a screen recording of the sign swinging in the app (Android
     emulator) would beat the still -->

## Step 2. One contract, three languages

The app stores one JSON document under the key `door_sign_state`:

```json
{
  "version": 1,
  "sign": {
    "id": "tree",
    "title": "Decorating the tree",
    "images": {
      "square": "door_sign_tree_square",
      "wide": "door_sign_tree_wide",
      "tall": "door_sign_tree_tall"
    },
    "updatedAt": 1767225600000
  }
}
```

Each value in `images` is itself a storage key: `home_widget` saves the PNG as
`home_widget/<key>.png` in the shared container and stores its path under that
key. Each widget picks the shape closest to its own proportions. The title
travels too, so the widget can use it as the accessibility label.

All names that must match across languages live in one Dart file, which points
at its Swift and Kotlin mirrors:

```dart
/// Change it only together with `DoorSignStore.swift`, `AppDelegate.swift`,
/// `MainActivity.kt` and `DoorSignWidgetProvider.kt`.
abstract final class DoorSignWidgetContract {
  static const homeScreenChannel = 'door_sign/home_screen';
  static const stateKey = 'door_sign_state';
  static const schemaVersion = 1;
  static const iOSAppGroupId = 'group.com.example.mySwiftDartKotlinApp';
  static const iOSKind = 'DoorSignWidget';
  static const androidProvider =
      'com.example.my_swift_dart_kotlin_app.widget.DoorSignWidgetProvider';
}
```

Every one of these strings is a bug waiting to happen. Two of them, the App
Group and the Android provider name, show up in the mistakes below; the
channel name comes back in Step 7.

## Step 3. Write, then redraw, one write at a time

Every time you pick a sign, the app renders the PNGs, writes the JSON and asks
the widgets to redraw. Simple, until two of those run at once.

### Mistake: two writes, the older one wins

**Symptom.** Tap two signs quickly, and sometimes the widget keeps the
*first* one.

**Cause.** Each write is several `await`s: render, save the file, save the
JSON, redraw. Two calls interleave, and whichever render finishes last writes
last, even if the user tapped it first. In the QR app the two writers were the
QR screen and the sync after sign-in, both doing read-modify-write on the same
JSON.

**Fix.** A process-wide queue: each write starts only after the previous one
finished.

```dart
Future<void> hang(DoorSign sign) => _enqueue(() async {
  final images = <String, String>{};
  for (final shape in DoorSignShape.values) {
    final key = 'door_sign_${sign.id}_${shape.name}';
    await storage.writePng(key, await render(sign, shape));
    images[shape.name] = key;
  }
  final state = DoorSignWidgetState(
    signId: sign.id,
    title: sign.title,
    images: images,
    updatedAt: .now(),
  );
  await storage.writeString(DoorSignWidgetContract.stateKey, jsonEncode(state.toJson()));
  await storage.refreshWidgets(); // HomeWidget.updateWidget(...)
});

Future<void> _enqueue(Future<void> Function() write) {
  final result = _queue.then((_) => write());
  _queue = result.catchError((Object _) {}); // a failed write must not block the next
  return result;
}
```

The demo has a test for exactly this: it makes the first render slow and
checks that the second sign wins.

## Step 4. The iOS widget

The extension is a `StaticConfiguration` for the small, medium, large and
(on iPad) extra large families. It reads the JSON from the App Group, picks
the shape for its family and shows that PNG:

```swift
struct DoorSignProvider: TimelineProvider {
    // ...
    // The app reloads the widget after every write, so nothing is scheduled here.
    func getTimeline(in context: Context, completion: @escaping (Timeline<DoorSignEntry>) -> Void) {
        completion(Timeline(entries: [entry(in: context)], policy: .never))
    }

    /// The `DoorSignShape` from Dart closest to the family's proportions.
    private func shape(for family: WidgetFamily) -> String {
        switch family {
        case .systemMedium, .systemExtraLarge: "wide"
        default: "square"
        }
    }
}
```

<!-- image: screenshots/ios-widget-large-medium.png | caption: The same sign in a large and a medium iOS widget: the square and the wide picture. -->

The `tall` shape is for Android only: the tallest iOS family, large, is still
nearly square.

The extension supports iOS 15, like the app. `containerBackground` and
`contentMarginsDisabled` only exist from iOS 17, so they sit behind
`#available` checks, and iOS 15 and 16 get a plain background instead.

Adding a Widget Extension target to a Flutter app is where most of my
mistakes happened.

### Mistake: `Cycle inside Runner`

**Symptom.** The first build after adding the extension fails. Adding the
target to this demo reproduced it immediately:

```text
Error (Xcode): Cycle inside Runner; building could produce unreliable results.
This usually can be resolved by moving the shell script phase 'Thin Binary'
so that it runs before the build phase that depends on its outputs.
Cycle details:
→ Target 'Runner' has process command with output '<project>/build/ios/Debug-iphonesimulator/Runner.app/Info.plist'
○ Target 'Runner' has copy command from '<project>/build/ios/Debug-iphonesimulator/DoorSignWidgetExtension.appex' to '<project>/build/ios/Debug-iphonesimulator/Runner.app/PlugIns/DoorSignWidgetExtension.appex'
○ That command depends on command in Target 'Runner': script phase “Thin Binary”
```

**Cause.** Xcode appends the new **Embed Foundation Extensions** phase at the
end of the `Runner` target, after Flutter's **Thin Binary** script. The script
works on the finished app bundle, the embed step writes into that bundle, and
each now waits for the other.

**Fix.** In `Runner > Build Phases`, drag **Embed Foundation Extensions**
above **Thin Binary**. The error message suggests the opposite move; moving the
embed phase up is the one that keeps Flutter's script last.

### Mistake: the widget always shows the empty state

**Symptom.** The app writes, `updateWidget` succeeds, and the widget still
says "Open the app" (in the QR widget: "Sign in to the app").

**Cause.** The app and the extension look at different App Groups. Dart
writes to one container, Swift reads from another, and both are "correct" in
isolation. There are three places that must agree: the Dart constant, the
app's entitlements, and the extension's entitlements.

**Fix.** Define the group once per target as a build setting and reuse it
everywhere:

```xml
<!-- Runner.entitlements and DoorSignWidget.entitlements -->
<key>com.apple.security.application-groups</key>
<array>
    <string>$(APP_GROUP_ID)</string>
</array>
```

```xml
<!-- DoorSignWidget/Info.plist: exposes the same value to Swift -->
<key>AppGroupId</key>
<string>$(APP_GROUP_ID)</string>
```

`APP_GROUP_ID` is `group.com.example.mySwiftDartKotlinApp` in both targets.
Watch out for "clever" values like `group.$(PRODUCT_BUNDLE_IDENTIFIER)`: in the
extension that expands to the *widget's* bundle ID, which is a different
group. With several flavors, derive the group from the app's bundle ID in Dart
(the QR app does `'group.' + packageName`) and set it per configuration in
Xcode.

### Mistake: the widget silently keeps the old picture

**Symptom.** The app writes a new sign, `updateWidget` succeeds, the
timeline reload even logs `success`, and the home screen still shows the
previous sign. No crash, no error in the Flutter console.

I reproduced it on this demo by rendering the PNG at 3000 x 3000 instead of
900 x 900. The only trace is in the extension's log (Console.app, or
`xcrun simctl spawn booted log stream` with a filter on `archival`):

```text
DoorSignWidgetExtension [com.apple.chrono:archiving] Widget archival failed
due to image being too large [4] - (3000, 3000), totalArea: 9000000 > max[1069415.600000].
```

<!-- image: screenshots/ios-widget-stale.png | caption: The app has hung a new sign, and both widgets still show the previous one. -->

**Cause.** WidgetKit doesn't keep your view alive. It renders it once and
archives the result, images included, and it refuses images whose area is
too large for the widget. For a small widget on an iPhone 18 Pro simulator
the limit was about 1.07 million pixels: 900 x 900 (810,000) passes,
3000 x 3000 doesn't. When archiving fails, the home screen keeps the last
archive that worked. On the QR widget the same limit looked different: a
blank widget, because there was no earlier archive to fall back to.

**Fix.** Never hand WidgetKit the file as it is. Downsample it to the
widget's pixel size while reading, so the limit can't be hit whatever size
the app writes:

```swift
static func image(key: String, maxPixelSize: CGFloat) -> UIImage? {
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
```

`maxPixelSize` is the longer side of `context.displaySize` times 3, the
largest screen scale.

### Mistakes you only see in App Store Connect

These never show up in the simulator. They arrive as an email after the
first TestFlight upload.

**The extension's version differs from the app's.** A new target gets its
own `MARKETING_VERSION` and build number, while Flutter writes the app's
version into `Generated.xcconfig`. Fix: give the extension a one-line
xcconfig and set it as the target's base configuration:

```text
// ios/DoorSignWidget/DoorSignWidget.xcconfig
#include "../Flutter/Generated.xcconfig"
```

and use `$(FLUTTER_BUILD_NAME)` / `$(FLUTTER_BUILD_NUMBER)` in its
`Info.plist`. Don't include the Runner xcconfigs: they link the app's pods.

**The extension has no privacy manifest.** The widget reads `UserDefaults`, a
"required reason" API, and the app's `PrivacyInfo.xcprivacy` does not cover
the extension. Fix: add one to the extension with reason `1C8F.1` (defaults
shared only within the App Group).

## Step 5. The Android widget

Android needs a receiver in the manifest, a metadata XML, a layout and a
provider. `home_widget` gives you `HomeWidgetProvider`, which passes the shared
preferences into `onUpdate`:

```kotlin
class DoorSignWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val sign = DoorSignState.read(widgetData)

        appWidgetIds.forEach { appWidgetId ->
            val size = WidgetSize.of(context, appWidgetManager.getAppWidgetOptions(appWidgetId))
            // home_widget stores the absolute path of the PNG under its key.
            val image = sign?.images?.get(size.shape)
                ?.let { widgetData.getString(it, null) }
                ?.let { decode(it, size.maxPixels) }
            val views = RemoteViews(context.packageName, R.layout.door_sign_widget).apply {
                // show the image or the empty state, then:
                setOnClickPendingIntent(android.R.id.background, tapIntent(context, appWidgetId, sign?.signId))
            }
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }

    // The user resized the widget: redraw it with the picture for its new shape.
    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        onUpdate(context, appWidgetManager, intArrayOf(appWidgetId), HomeWidgetPlugin.getData(context))
    }
}
```

Unlike iOS, the Android widget has no fixed families. `WidgetSize.of` reads
the size the launcher reports, picks `wide`, `tall` or `square` by its
proportions, and `onAppWidgetOptionsChanged` swaps the picture when the user
resizes the widget. `decode` uses `inSampleSize` to load the PNG at no more
than twice the widget's size: `RemoteViews` refuse bitmaps above a memory
limit tied to the screen size, the same kind of trap as WidgetKit's.

`updatePeriodMillis="0"` in `door_sign_widget_info.xml` turns off the
system's periodic updates; the app is the only thing that redraws the widget.

### Mistake: the Android widget never updates

**Symptom.** iOS updates instantly. The Android widget keeps its first
picture forever.

**Cause.** `HomeWidget.updateWidget` finds the provider by class name. With
`androidName: 'DoorSignWidgetProvider'` the plugin prepends the
**application ID**, giving `com.example.my_swift_dart_kotlin_app.DoorSignWidgetProvider`.
The class actually lives in the `.widget` subpackage. With flavors it gets
worse: an `applicationIdSuffix` such as `.dev` changes the application ID but
not the Kotlin package, so the name breaks only in some builds. Recent
`home_widget` versions return an error for a missing class; if your write
code ignores the returned future, you never see it.

**Fix.** Pass the fully qualified class name, keep it in the contract, and let
errors from `updateWidget` surface:

```dart
await HomeWidget.updateWidget(
  iOSName: DoorSignWidgetContract.iOSKind,
  qualifiedAndroidName: DoorSignWidgetContract.androidProvider,
);
```

### Mistake: every widget opens the same item

**Symptom.** With two widgets on the home screen showing different things,
tapping either one opens the same thing: whatever the last-drawn widget shows.

**Cause.** Android decides whether two `PendingIntent`s are "the same" by
their request code and their intent's action, data, component and categories.
**Extras don't count.** With one request code for all widgets and the item ID
in an extra, every `PendingIntent.getActivity(..., FLAG_UPDATE_CURRENT)`
overwrites the previous one, and all widgets share the last.

**Fix.** Use the widget ID as the request code, and put the item into the
intent's data URI:

```kotlin
private fun tapIntent(context: Context, appWidgetId: Int, signId: String?): PendingIntent {
    val uri = Uri.parse("doorsign://sign").buildUpon().apply {
        if (signId != null) appendQueryParameter("id", signId)
    }.build()
    val intent = Intent(context, MainActivity::class.java)
        .setAction(HomeWidgetLaunchIntent.HOME_WIDGET_LAUNCH_ACTION)
        .setData(uri)
    return PendingIntent.getActivity(
        context,
        appWidgetId, // one request code per widget
        intent,
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )
}
```

The door sign shows one sign on every widget, so it would survive the bug.
The QR widget, where each widget can show a different company, did not.

## Step 6. Tap back into the app

On iOS the view sets `.widgetURL(tapURL)`; on Android the tap intent carries
the same URI. The `homeWidget` query item on iOS and the
`HOME_WIDGET_LAUNCH_ACTION` on Android make the tap arrive in Dart. The empty
widget has no sign, so the `id` is added only when there is one:

```swift
// `homeWidget` lets `HomeWidget.widgetClicked` in Dart recognize the URL.
private var tapURL: URL? {
    var components = URLComponents(string: "doorsign://sign")
    components?.queryItems = [URLQueryItem(name: "homeWidget", value: nil)]
    if let sign = entry.sign {
        components?.queryItems?.append(URLQueryItem(name: "id", value: sign.signId))
    }
    return components?.url
}
```

```dart
Stream<Uri> taps() async* {
  final launch = await HomeWidget.initiallyLaunchedFromHomeWidget();
  if (launch != null) yield launch; // the tap that started the app
  yield* HomeWidget.widgetClicked.where((uri) => uri != null).cast<Uri>();
}
```

The iOS app also registers the `doorsign` URL scheme in `Info.plist`. The
demo app uses the UIScene lifecycle, and `home_widget` 0.10 handles widget
URLs in scene callbacks too, so no extra code is needed in `SceneDelegate`.

<!-- image: screenshots/ios-opened-from-widget.png | caption: A tap on the widget opens the app on the sign it shows. -->

## Step 7. One method channel of our own: "Add to home screen"

Everything so far went through `home_widget`. Under the hood every plugin is
the same thing: a method channel, a named pipe between Dart and native code
that carries a method name and a few values. Here is one written by hand, for
the question every widget app has: is the widget on the home screen yet, and
can the app put it there?

The platforms answer differently. Android 8+ lets the app ask the launcher to
show its own "Add widget" dialog (`requestPinAppWidget`), if the launcher
supports it. iOS has no such API: the app can only check which widgets are
installed and explain the long-press. (`home_widget` wraps the Android half
as `requestPinWidget`; writing it by hand shows what that wrapper is.)

Dart calls two methods and gets plain maps and booleans back:

```dart
class DoorSignHomeScreen {
  static const _channel = MethodChannel(DoorSignWidgetContract.homeScreenChannel);

  Future<HomeScreenStatus?> status() async {
    final status = await _channel.invokeMapMethod<String, bool>('status');
    return (
      pinned: status?['pinned'] ?? false,
      canRequestPin: status?['canRequestPin'] ?? false,
    );
  }

  Future<bool> requestPin() async =>
      await _channel.invokeMethod<bool>('requestPin') ?? false;
}
```

Kotlin answers in `MainActivity.configureFlutterEngine`:

```kotlin
MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "door_sign/home_screen")
    .setMethodCallHandler { call, result ->
        val manager = AppWidgetManager.getInstance(this)
        val provider = ComponentName(this, DoorSignWidgetProvider::class.java)
        when (call.method) {
            "status" -> result.success(
                mapOf(
                    "pinned" to manager.getAppWidgetIds(provider).isNotEmpty(),
                    "canRequestPin" to (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                        manager.isRequestPinAppWidgetSupported),
                ),
            )
            "requestPin" -> result.success(
                Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                    manager.isRequestPinAppWidgetSupported &&
                    manager.requestPinAppWidget(provider, null, null),
            )
            else -> result.notImplemented()
        }
    }
```

Swift answers in `AppDelegate`. With the UIScene lifecycle that is
`didInitializeImplicitFlutterEngine`, not `didFinishLaunching`, and the
messenger comes from the engine bridge:

```swift
func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
  GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  let channel = FlutterMethodChannel(
    name: "door_sign/home_screen",
    binaryMessenger: engineBridge.applicationRegistrar.messenger())
  channel.setMethodCallHandler { call, result in
    switch call.method {
    case "status":
      WidgetCenter.shared.getCurrentConfigurations { configurations in
        let pinned = (try? configurations.get())?.contains { $0.kind == "DoorSignWidget" } ?? false
        DispatchQueue.main.async { result(["pinned": pinned, "canRequestPin": false]) }
      }
    case "requestPin":
      result(false) // iOS has no API to add a widget for the user
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}
```

Two details matter. `getCurrentConfigurations` calls back on a background
queue, and Flutter wants `result` on the main thread. And the user adds the
widget outside the app, so the app asks again every time it comes back, with
an `AppLifecycleListener(onResume: ...)`.

The channel name lives in the contract on the Dart side, but in Swift and
Kotlin it and the method names are plain strings, the same kind of bug as the
App Group. The tests answer the channel with
`setMockMethodCallHandler`, so a typo on the Dart side fails a test instead of
throwing `MissingPluginException` on a phone. With more than a couple of
methods, generate the bindings with
[`pigeon`](https://pub.dev/packages/pigeon) instead.

<!-- image: screenshots/android-app.png | caption: The app knows the widget is already on the home screen. -->

<!-- image: screenshots/android-widget-wide.png | caption: The wide Android widget, right after the app hung the new sign. -->

## Step 8. The widget learns to move (Android 16+)

The sign swung in the app, so why not on the home screen? The usual answer is
that home screen widgets can't animate, and for ten years that was true. But I
remembered seeing animated widgets somewhere, so I went through the latest
Android news.

That answer is out of date. At Google I/O 2026 Google introduced **Remote
Compose**, the new rendering engine under Jetpack Glance. A widget is no longer only a layout;
it can be a small document of drawing operations plus expressions of the
clock, and the launcher plays it frame by frame on its own. Google's examples
are shapes that morph, buttons that pop on tap and confetti. It needs
Android 16; older versions keep the static widget.

The obvious road was closed:

- **Glance has no animation API.** Glance `1.3.0-alpha02` switches to the
  Remote Compose backend only for its own components (Material 3 buttons,
  snapping lists), and their animations are built in. There is no
  `Modifier.animate` for your own content.
- **The layer underneath is still private.** `androidx.compose.remote` writes
  the documents, and its whole writer API is marked
  `@RestrictTo(LIBRARY_GROUP)`, in the `alpha14` Glance ships with and still
  in `alpha25`. For now Google lets only Glance use it.
- **The platform door is public.** A new `RemoteViews` constructor takes the
  document bytes:
  `RemoteViews(RemoteViews.DrawInstructions.Builder(listOf(bytes)).build())`.
  The widget profile Glance uses allows exactly what a door sign needs:
  bitmaps, rotate, translate, and float expressions of the time.

So this step uses the restricted API with `@SuppressLint("RestrictedApi")`,
pinned to the same version as Glance. Fine for a demo; for production I'd wait
for a public API.

The rule from Step 1 still holds: Dart draws every pixel. The painter learned
to paint one layer at a time:

```dart
enum DoorSignLayer { all, scene, snow, board }

// Sky, drift and garland, one per shape. Never moves.
renderDoorSignPng(sign, shape, layer: .scene);
// Flakes on a transparent square that repeats vertically.
renderDoorSignPng(sign, .square, layer: .snow);
// Ropes, board, emoji, title and nail, transparent around them.
renderDoorSignPng(sign, .square, layer: .board);
```

On Android, `hang` from Step 3 writes these layers next to the still PNGs,
and the JSON gets an optional `layers` object with their keys. It's
optional, so the iOS widget and older Android versions ignore it and keep
showing the still PNG. Kotlin only stacks the layers and moves two of them:

```kotlin
// Seconds since the start of the hour. Both loops fit a whole number of
// times into an hour, so nothing jumps when it wraps.
val t = RemoteContext.FLOAT_CONTINUOUS_SEC

drawBitmap(sceneId, 0f, 0f, w, h, null)

// Snow: tiles slide down one tile every 12 seconds.
val fall = floatExpression(t, side / 12f, MUL, side, MOD)
save()
translate(0f, fall)
// ... draw the snow tile in a grid ...
restore()

// Board: sin(t) * 5 degrees around the nail, one sway every 3 seconds.
val angle = floatExpression(t, (2 * PI / 3).toFloat(), MUL, SIN, 5f, MUL)
save()
rotate(angle, nailX, nailY)
drawBitmap(boardId, left, top, left + side, top + side, title)
restore()
```

`save()` and `restore()` matter: without them the board would inherit the
snow's `translate` and fall with it.

The expressions are written in reverse Polish notation and travel inside the
document. Nothing in the app runs per frame: I killed the app's process,
and the snow kept falling and the board kept swinging. A tap still opens the
app: the document marks a click area with an id, and the `RemoteViews` maps
that id to the same `PendingIntent` as before.

Older Android versions get the same JSON and draw the still PNG, so there is
one data contract and two renderers. `onUpdate` from Step 5 picks one:

```kotlin
val tap = tapIntent(context, appWidgetId, sign?.signId)
val views = animatedViews(context, widgetData, sign, size, tap) // Android 16+, null otherwise
    ?: stillViews(context, widgetData, sign, size, tap)
appWidgetManager.updateAppWidget(appWidgetId, views)
```

<!-- image: screenshots/android-widget-animated.gif | caption: The animated widget on Android 16+. The app's process is dead while it plays. -->

### Mistake: `force-stop` turned the widget into a grey icon

**Symptom.** To prove the app wasn't running, I force-stopped it. The
animated widget disappeared; the launcher showed the app icon on a grey card.

**Cause.** `adb shell am force-stop` puts the app in the *stopped* state, and
Android greys out a stopped app's widgets until the user opens it again. The
grey card had nothing to do with the animation.

**Fix.** Test with `adb shell am kill <package>`, which kills the process the
way the system kills a background app. The widget keeps animating with no
process at all.

## Step 9. iOS: falling snow through a hack

An iOS widget can't play an animation loop of its own: there is no public API
for it. The one thing WidgetKit keeps moving by itself is a clock hand. Apple's
Clock widget turns its hands with a SwiftUI modifier that WidgetKit's binary
exports and its public interface leaves out: `_clockHandRotationEffect`.

A clock hand only rotates, so the snow goes on the rim of a huge wheel. Its
center sits three widget sides to the left, and through the small window of
the widget the rim moves almost straight down. Small flakes ride one wheel and
big flakes a faster one, so the snow keeps its depth. The sky and the board
are still Dart's layers from Step 8. Only the flakes are SwiftUI circles: a
picture covering the whole rim would break WidgetKit's image limit.

```swift
wheel
    .frame(width: outer * 2, height: outer * 2)
    ._clockHandRotationEffect(
        .custom(period), // seconds per turn
        publisher: DatePublisher(fps: 30, name: "DoorSignSnow"),
        anchor: .center,
        ticksPerRotation: nil,
        rotationPeriod: nil
    )
    .position(center) // three widget sides to the left
```

The board stays still. Rotations only add up, so no combination of them
swings back and forth.

The compiler doesn't know this modifier. A build phase copies the SDK's
WidgetKit interface into the build folder and appends the missing
declarations. The widget target finds that copy first, and the calls still
link against the real WidgetKit:

```swift
extension SwiftUI.View {
  public func _clockHandRotationEffect(
    _ period: WidgetKit._ClockHandRotationEffect.Period,
    publisher: WidgetKit.DatePublisher,
    anchor: SwiftUI.UnitPoint,
    ticksPerRotation: Swift.Double?,
    rotationPeriod: Swift.Double?
  ) -> some SwiftUI.View
}
```

There is also a simpler variant, `_clockHandRotationEffect(_:in:anchor:)`. It
compiled, linked, and left the view standing still on iOS 27. Only the one
with an explicit `DatePublisher` turned.

<!-- image: screenshots/ios-widget-animated.gif | caption: The snow on iOS 27 rides an undocumented clock hand modifier. The board can't swing. -->

This is a hack, and I'm calling it one. An undocumented API can change or
disappear in any iOS release, and App Review may reject an app that calls it.
The demo calls it only on iOS 17+, falls back to the still picture, and stays
still when Reduce Motion is on.

Apple, SwiftUI team, please take a look. Android 16 opened a public door for
animated widgets in the platform (`RemoteViews.DrawInstructions`), and Google
showed them on stage at I/O. On iOS, a little falling snow takes an
undocumented modifier and a patched module interface. Widgets deserve a public
way to move. I filed it as a suggestion, FB25967435. If you want this too,
file your own feedback and mention that number: every duplicate helps.

## Shipping: the extension is a second product

For Apple, your widget is not a part of your app. It's a separate signed
bundle, like a grown-up kid moving out: it needs its own ID, its own paperwork,
and a key to the fridge it shares with the app. Writing the widget was the fun
part. Then I added one capability and unlocked a side quest:

1. **Get the shared fridge.** Enable App Groups on the app's App ID in Apple's
   developer portal.
2. **Get the kid an ID.** Register a separate bundle ID for the widget
   (`<app ID>.DoorSignWidget`) and give it the same App Group.
3. **Redo all the paperwork.** Step 1 quietly marked the app's distribution
   profile as **Invalid**. Regenerate it, then create a brand new one for the
   widget.
4. **Tell CI about the new family member.** Swap the app's profile in its
   variable, add one for the widget, and list both in the export options.

No single step is hard. The catch is that they live in different places (the
portal, Xcode, the CI settings), and you find out you skipped one only at the
very end of the pipeline, as a signing error. Fix, push, wait, repeat.

It was freaking hell. And this comes right after a chapter where we patched
WidgetKit's module interface to make snow fall. That one was more fun.

### Mistake: profiles became invalid

**Symptom.** After enabling App Groups on the app's App ID, the next build
can't be signed.

**Cause.** Changing an App ID's capabilities marks every existing profile for
it as **Invalid**. Builds already in TestFlight keep working, which makes it
easy to miss until the next release.

**Fix.** Regenerate the app's profile right after the capability change, and
create the widget's profile at the same time.

### Mistake: the archive builds, the export fails

**Symptom.** In CI, `xcodebuild archive` succeeds and `-exportArchive` fails.

**Cause.** `ExportOptions.plist` maps each bundle ID to a profile. It listed
only the app.

**Fix.** Add the widget's bundle ID and profile to `provisioningProfiles`, and
check both profiles before the build starts (same team, the widget bundle ID is
`<app ID>.DoorSignWidget`, both contain the App Group), so CI fails in the
first second with a readable message instead of after a 15-minute archive.

## Cheat sheet

| Symptom | Cause | Fix |
| --- | --- | --- |
| `Cycle inside Runner` | Embed phase after Flutter's Thin Binary | Move **Embed Foundation Extensions** above **Thin Binary** |
| iOS widget always empty | App and extension use different App Groups | One `APP_GROUP_ID` for both targets and Dart |
| iOS widget keeps the old picture | Image area over WidgetKit's archive limit | Downsample to the widget's pixel size |
| Extension version warning | Extension has its own version | `#include "../Flutter/Generated.xcconfig"` |
| Privacy reason requested | Extension has no privacy manifest | Its own `PrivacyInfo.xcprivacy`, reason `1C8F.1` |
| Android widget never updates | Wrong provider name in `updateWidget` | `qualifiedAndroidName` with the full class name |
| Every Android widget opens the same item | Shared `PendingIntent` request code | Widget ID as request code, item in the URI |
| Older write wins | Interleaved async writes | A serial write queue |
| Signing fails after adding App Groups | Profiles invalidated | Regenerate profiles right away |
| CI export fails | No widget profile in export options | Add it, validate profiles up front |
| Animated widget turns into a grey icon | `force-stop` puts the app in the stopped state | Test with `am kill` instead |

## What I'd tell myself before starting

- Let the app own the data; keep the widget a renderer.
- Draw images once, in Flutter.
- Put every shared string in one contract file and version the JSON.
- Redraw on write; don't schedule refreshes you don't need.
- Treat the iOS extension as a second product from day one: App ID,
  capability, profile, export options, CI variable.

## The real one, and the demo

The QR widget at work was end-to-end: I agreed the design with marketing
myself and sent them screenshots straight from the simulator. Most rows of
the cheat sheet above are where its two days went.

The demo's full code (Dart, Swift and Kotlin, comments included) is about
1,900 lines plus 400 lines of tests, and a sixth of it is the painter. It's
all on GitHub: https://github.com/erkanybekov/my_swift_dart_kotlin_app

## Merry Christmas, and what comes next

Merry Christmas and a happy New Year! May your widgets refresh on time and
your builds stay green over the holidays.

More articles are coming. I'll keep sharing the crazy things I try, now as an
engineer and not only a mobile developer: backend, DevOps and mobile. This
blog is my engineering journal, and every new finding goes in here for you
too.

What broke in your widget? Tell me in the responses.
