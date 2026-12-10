<!--
DRAFT for Medium. Before publishing:

1. Confirm which mistakes you really hit on the QR widget. Only confirmed ones
   become first-person stories; the rest stay as "watch out for" notes or go.
   [ ] 1  Cycle inside Runner (also reproduced on this demo, see the real log)
   [ ] 2  App Group mismatch -> widget always in the empty state
   [ ] 3  iOS widget keeps the old picture: PNG too large for WidgetKit
          (reproduced on this demo, real log line in the article)
   [ ] 4  Wrong qualifiedAndroidName -> Android widget never updates
   [ ] 5  Shared PendingIntent request code -> every widget opens the same item
   [ ] 6  Two writes raced and overwrote the JSON -> write queue
   [ ] 7  App Store Connect: extension version differs from the app
   [ ] 8  App Store Connect: missing privacy manifest in the extension
   [ ] 9  Profiles became Invalid after enabling App Groups
   [ ] 10 CI: archive OK, IPA export failed without the widget profile
2. Decide whether to name the company and link the reel.
3. Screenshots in docs/article/screenshots/: ios-app.png,
   ios-widget-tree.png, ios-widget-asleep.png, ios-opened-from-widget.png,
   ios-widget-stale.png (the too-large experiment), plus the raw logs
   ios-cycle-error.txt and ios-image-too-large.txt.
   Still missing: the Android widget.
-->

# I shipped a Flutter home screen widget at work. Here is every mistake, replayed on a New Year door sign

At work I built a **My QR** home screen widget: a payment QR on the iPhone and
Android home screen, without opening the app. The widget is a few hundred
lines. Getting there took a data contract in three languages, a second signed
iOS target, new provisioning profiles, and a CI pipeline that suddenly had to
sign two bundles.

I can't show that code, so I rebuilt the same architecture on something small
and seasonal: a **door sign** for your home screen. You pick a sign in the
app ("Decorating the tree", "Wrapping gifts. Don't peek!", "Asleep till
January 2"), and it hangs on the home screen of your iPhone and your Android
phone. Tap it, and the app opens.

The demo is deliberately tiny, so the pattern and the mistakes are what you
see. Everything is Flutter for the app, Swift for WidgetKit and Kotlin for the
Android App Widget, glued together by
[`home_widget`](https://pub.dev/packages/home_widget).

<!-- screenshot: app + iOS widget + Android widget side by side -->

## The pattern in one picture

```text
Flutter app (Dart)
  picks a sign --> paints a PNG (same painter as the app preview)
       |
       v
  home_widget --writes JSON + PNG--> shared storage --read on redraw--> native widget
       |                              iOS:     App Group (UserDefaults + files)    iOS:     WidgetKit extension
       +--updateWidget()-----------> Android: SharedPreferences + app files       Android: AppWidgetProvider

tap on the widget --> doorsign://sign?id=tree --> the app opens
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
the same painter draws into a `PictureRecorder`:

```dart
Future<Uint8List> renderDoorSignPng(DoorSign sign, {double pixelRatio = 3}) async {
  final side = DoorSignPainter.designSize * pixelRatio; // 300 x 3 = 900 px
  final recorder = ui.PictureRecorder();
  DoorSignPainter(sign).paint(Canvas(recorder), Size.square(side));
  final picture = recorder.endRecording();
  final image = await picture.toImage(side.round(), side.round());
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

## Step 2. One contract, three languages

The app stores one JSON document under the key `door_sign_state`:

```json
{
  "version": 1,
  "sign": {
    "id": "tree",
    "title": "Decorating the tree",
    "imageKey": "door_sign_tree",
    "updatedAt": 1767225600000
  }
}
```

`imageKey` is also a storage key: `home_widget` saves the PNG and stores its
path under that key. The title travels too, so the widget can use it as the
accessibility label.

All names that must match across languages live in one Dart file, which points
at its Swift and Kotlin mirrors:

```dart
/// Change it only together with `ios/DoorSignWidget/DoorSignStore.swift` and
/// `android/.../widget/DoorSignWidgetProvider.kt`.
abstract final class DoorSignWidgetContract {
  static const stateKey = 'door_sign_state';
  static const schemaVersion = 1;
  static const iOSAppGroupId = 'group.com.example.mySwiftDartKotlinApp';
  static const iOSKind = 'DoorSignWidget';
  static const androidProvider =
      'com.example.my_swift_dart_kotlin_app.widget.DoorSignWidgetProvider';
}
```

Every one of these strings is a bug waiting to happen. Two of them, the App
Group and the Android provider name, show up in the mistakes below.

## Step 3. Write, then redraw, one write at a time

```dart
Future<void> hang(DoorSign sign) => _enqueue(() async {
  final imageKey = 'door_sign_${sign.id}';
  await storage.writePng(imageKey, await render(sign));
  final state = DoorSignWidgetState(
    signId: sign.id,
    title: sign.title,
    imageKey: imageKey,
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

### Mistake: two writes, the older one wins

**Symptom.** Tap two signs quickly, and sometimes the widget keeps the
*first* one.

**Cause.** Each write is several `await`s: render, save the file, save the
JSON, redraw. Two calls interleave, and whichever render finishes last writes
last, even if the user tapped it first. In the QR app the two writers were the
QR screen and the sync after sign-in, both doing read-modify-write on the same
JSON.

**Fix.** A process-wide queue: each write starts only after the previous one
finished. The demo has a test for exactly this: it makes the first render
slow and checks that the second sign wins.

## Step 4. The iOS widget

The extension is a `StaticConfiguration` with one family, `.systemSmall`,
reading the JSON from the App Group and showing the PNG:

```swift
struct DoorSignProvider: TimelineProvider {
    // ...
    // The app reloads the widget after every write, so nothing is scheduled here.
    func getTimeline(in context: Context, completion: @escaping (Timeline<DoorSignEntry>) -> Void) {
        completion(Timeline(entries: [entry(in: context)], policy: .never))
    }
}
```

The demo app still supports iOS 15, while the extension targets iOS 17, so it
can use `containerBackground` and `contentMarginsDisabled` without
availability checks. On older systems the widget is simply not in the gallery;
the app works as before.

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

**Cause.** WidgetKit doesn't keep your view alive. It renders it once and
archives the result, images included, and it refuses images whose area is
too large for the widget. For a small widget on an iPhone 18 Pro simulator
the limit was about 1.07 million pixels: 900 x 900 (810,000) passes,
3000 x 3000 doesn't. When archiving fails, the home screen keeps the last
archive that worked.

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
        // home_widget stores the absolute path of the PNG under its key.
        val image = sign?.let { widgetData.getString(it.imageKey, null) }?.let(BitmapFactory::decodeFile)

        appWidgetIds.forEach { appWidgetId ->
            val views = RemoteViews(context.packageName, R.layout.door_sign_widget).apply {
                // show the image or the empty state, then:
                setOnClickPendingIntent(android.R.id.background, tapIntent(context, appWidgetId, sign?.signId))
            }
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}
```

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

On iOS the view sets `widgetURL`; on Android the tap intent carries the same
URI. The `homeWidget` query item on iOS and the `HOME_WIDGET_LAUNCH_ACTION`
on Android make the tap arrive in Dart:

```swift
.widgetURL(URL(string: "doorsign://sign?homeWidget&id=\(sign.signId)"))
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

## Shipping: the extension is a second product

For Apple, the widget is a separate signed bundle. Everything the app has, the
extension needs again: an App ID (`<app ID>.DoorSignWidget`), the App Groups
capability, a distribution profile, an entry in the export options, and in CI
a variable with that profile.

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

## What I'd tell myself before starting

- Let the app own the data; keep the widget a renderer.
- Draw images once, in Flutter.
- Put every shared string in one contract file and version the JSON.
- Redraw on write; don't schedule refreshes you don't need.
- Treat the iOS extension as a second product from day one: App ID,
  capability, profile, export options, CI variable.

The demo's full code (Dart, Swift and Kotlin, comments included) is about
900 lines, and a quarter of that is the painter.
<!-- TODO: link to the repo if you publish it. -->

## The real one

<!-- TODO: personal part. Why the QR widget was end-to-end: agreeing the
     design with marketing yourself, sending them simulator screenshots.
     Then the reel: https://www.instagram.com/reel/DghkmvpuUiZ/
     Decide whether to name the company. -->
