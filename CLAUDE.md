# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project state

Freshly generated Flutter app (`flutter create`, stable channel, Flutter 3.47.9 / Dart 3.13.7) targeting Android, iOS, macOS, web, Linux and Windows. All Dart code is still the counter template in `lib/main.dart`; `test/widget_test.dart` tests that template. The name signals the intent: Dart UI with Swift (iOS/macOS) and Kotlin (Android) native code. There is no git repo yet.

The Flutter SDK comes from FVM (`~/fvm/default`). The project has no `.fvmrc` pin, so `flutter` resolves to the global FVM default.

## Commands

```bash
flutter pub get                      # after any pubspec.yaml change
flutter run -d <device-id>           # `flutter devices` lists ids; r = hot reload, R = hot restart
flutter analyze                      # must stay at "No issues found!"
dart format .                        # Dart formatting
dart fix --apply                     # auto-fix lint violations
flutter test                         # all tests
flutter test test/widget_test.dart   # one file
flutter test --plain-name "Counter increments smoke test"   # one test by name
flutter build apk | appbundle | ios | macos | web
```

Before calling a Dart change done, run `dart format .`, `flutter analyze` and `flutter test`.

## Architecture and layout

- **Dart:** `lib/main.dart` → `MyApp` (`MaterialApp`, Material 3 theme from `ColorScheme.fromSeed`) → `MyHomePage` (StatefulWidget). There is no state-management package, router or DI yet. When `lib/` grows, use feature-first folders (`lib/features/<feature>/…`, shared code in `lib/core/`) and mirror them under `test/`.
- **Android:** Kotlin DSL Gradle (`android/*.gradle.kts`), JVM 17. Entry point is `android/app/src/main/kotlin/com/example/my_swift_dart_kotlin_app/MainActivity.kt` (a bare `FlutterActivity`). Override `configureFlutterEngine` there to register `MethodChannel`/`EventChannel` handlers.
- **iOS:** uses the **UIScene lifecycle**: `SceneDelegate` (a `FlutterSceneDelegate`) plus `AppDelegate` implementing `FlutterImplicitEngineDelegate`. Plugins are registered in `didInitializeImplicitFlutterEngine(_:)`, not `didFinishLaunching`. Register custom platform channels there too, through `engineBridge`. There is no Podfile. Deployment target is iOS 15.0.
- **macOS:** `macos/Runner/MainFlutterWindow.swift` is where the engine is created. Network and file access need entitlements in **both** `DebugProfile.entitlements` and `Release.entitlements`.
- **Platform channels:** channel names and method or argument names must match exactly across Dart, Swift and Kotlin. Prefer `package:pigeon` for type-safe generated bindings over hand-written string-keyed channels.

## Rules

**Dart / Flutter**
- Lints are `package:flutter_lints/flutter.yaml` (`analysis_options.yaml`). The analyzer excludes all platform folders, so Swift and Kotlin get no lint coverage from `flutter analyze`.
- The codebase uses Dart **dot shorthands** (`.fromSeed(...)`, `mainAxisAlignment: .center`). Use them where the type is inferable.
- Use `const` constructors and `super.key`. Mark widget fields `final`. Split large `build` methods into small widget classes, not helper methods that return `Widget`.
- Take colors and text styles from `Theme.of(context).colorScheme` and `.textTheme`. Don't hardcode `Colors.*` in widgets.
- Check `context.mounted` after any `await` before using `BuildContext`.
- Use `debugPrint` or `dart:developer` `log`, not `print` (the `avoid_print` lint is on).
- Add packages with `flutter pub add <pkg>`, which keeps `pubspec.lock` in sync.

**Generated files: never hand-edit**
- `.metadata`, `pubspec.lock`
- `**/GeneratedPluginRegistrant.*`, `ios/Flutter/Generated.xcconfig`, `ios/Flutter/flutter_export_environment.sh`, `**/Flutter/ephemeral/`
- `linux/flutter/generated_*`, `windows/flutter/generated_*`

**Release blockers (template defaults still in place)**
- Android `applicationId`/`namespace` and the iOS bundle ID are still `com.example.*`.
- The Android `release` build type is signed with the **debug** keystore (`android/app/build.gradle.kts`).
- The app version comes from `version:` in `pubspec.yaml` (`1.0.0+1` = name+build). Bump it there, not in native files.
