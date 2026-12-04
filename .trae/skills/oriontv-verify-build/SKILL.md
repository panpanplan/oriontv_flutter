---
name: oriontv-verify-build
description: Verifies and ships Flutter changes in this repo — format, analyze, test, macOS release build, then commit and push to origin main. Use after editing Dart code or adding a dependency. Do not use for non-code tasks or other projects.
---

# OrionTV Flutter — Verify, Build & Ship

Standard workflow for any Dart / Flutter code change in this repo. Run these in order. Stop and fix on the first failure.

Workspace root: `/Users/zhangpan/Project/service/OrionTV/oriontv_flutter`
Remote: `https://github.com/panpanplan/oriontv_flutter.git`, branch `main`.

## 1. Format

```bash
dart format lib/ test/
```

Only pass the files you changed plus `test/` when touching shared code. `dart format` does not need the sandbox override, but it is harmless to include.

## 2. Analyze

```bash
flutter analyze
```

Must print `No issues found!`. Fix everything it reports before building.

## 3. Test

```bash
flutter test
```

Must print `All tests passed!` (currently 62 tests). Do not skip; UI-wiring changes can break widget tests.

## CRITICAL — Sandbox override for all flutter/dart commands

`flutter analyze`, `flutter test`, `flutter build`, and `flutter pub get` write to the Flutter SDK cache at `~/SDK/flutter/bin/cache` (e.g. `engine.stamp`). The default sandbox blocks these writes with `Permission denied`.

**Every `flutter` / `dart` command that touches the SDK cache MUST run with `dangerouslyDisableSandbox: true`.** This includes analyze, test, build, and pub get. `dart format` on local files usually works without it.

For macOS builds, also run them in the background (`run_in_background: true`) since they take minutes; you will be notified on completion.

## 4. macOS release build

```bash
flutter build macos --release
```

- Run background with sandbox disabled.
- On success prints `✓ Built build/macos/Build/Products/Release/OrionTV.app`.
- Artifact: `build/macos/Build/Products/Release/OrionTV.app` (~74–78 MB).
- The `xcodebuild ... IDESchemeActionsInvocationRecord ... missing operatingSystemVersion` line and the `video_player_avfoundation` Swift `createArgsCodec` optionality warning are harmless third-party noise — not failures.
- The `.app` is unsigned. Tell the user: first open may be blocked by Gatekeeper; right-click → Open to allow.

## 5. Adding a pub dependency

1. Edit `pubspec.yaml` (pin an explicit version, e.g. `window_manager: 0.4.2`).
2. Run `flutter pub get` (sandbox disabled).
3. `pub get` regenerates platform plugin registrants — these MUST be committed:
   - `macos/Flutter/GeneratedPluginRegistrant.swift`
   - `macos/Podfile.lock`
   - `linux/flutter/generated_plugin_registrant.cc`
   - `linux/flutter/generated_plugins.cmake`
   - `windows/flutter/generated_plugin_registrant.cc`
   - `windows/flutter/generated_plugins.cmake`
   - `pubspec.yaml` + `pubspec.lock`
4. For `window_manager` specifically, also add `await windowManager.ensureInitialized();` (guarded by `if (!kIsWeb)`) in `lib/main.dart` before `runApp`, or it will not function at runtime.

## 6. Commit & push

1. `git status --short` — confirm only intended files changed. `build/` is gitignored; if it appears, do not commit it.
2. Stage specific files (prefer over `git add -A`):
   ```bash
   git add <each changed file path>
   ```
3. Commit with a Chinese summary matching repo convention. Use a heredoc for multi-line messages:
   ```bash
   git commit -m "$(cat <<'EOF'
   <title line>

   - <bullet 1>
   - <bullet 2>
   EOF
   )"
   ```
   Never `--amend` unless explicitly asked; never `--no-verify`; never force-push to `main`.
4. Push (sandbox disabled for network):
   ```bash
   git push origin main
   ```
5. Report the commit SHA, the `from..to` range, and a one-line summary of what shipped.

## Project gotchas (already resolved — do not reintroduce)

- **Riverpod 3 `Override` type is not exported** by the public barrel `flutter_riverpod.dart`. Do not name `Override` as a type. Use a local function with inferred return type and a null-aware list element: `ProviderScope(overrides: [?cookieOverride], ...)`. Putting a typed `List<Override>` anywhere breaks the build.
- **`strict_top_level_inference` lint**: top-level functions need explicit return types or must be local. Keep override-builders as local functions inside `main()`.
- **Player control wiring**: `PlayerNotifier` exposes `seekToHandler` / `togglePlayPauseHandler` / `setRateHandler` as `void Function` fields, registered by `PlayScreen._registerPlayerHandlers()` via a `GlobalKey<VideoPlayerViewState>`. `VideoPlayerViewState` is intentionally public for this. Do not make it private.
- **Player controls visibility**: `PlayerControls` renders only when `playerState.showControls` is true. The desktop entry point is a `GestureDetector` (tap to toggle) + `MouseRegion` (hover resets the 5s hide timer) in `play_screen.dart`. If controls "don't appear", check that these are still wired.
