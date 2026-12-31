# Dayframe

Native iOS 17+ image-first habit tracker, built from the WidgetTest targets. Keep both targets enabled. The Home Screen kind is still CounterTest. Widget registration may require removing the old test widget and adding **Dayframe → Habit photo** after installation. Keep the app installed during an update.

## Use

1. Open Journal. Use + to add a habit or tap a habit to see its calendar and edit it. Choose an icon, color and time of day. Tap the title to filter and use the calendar icon to switch between daily and weekly check-ins. Progress summarizes active habits by week or month.
2. Open Widgets and tap the sliders. Choose Classic or Quad Heatmap for up to four habits, Siste 4 måneder for one, or Alle vaner for up to three. Use Photo to choose, pinch, pan, adjust, replace or remove. Use Style for colors, text, dividers, buttons and streaks. Tap Save.
3. Add Habit photo. Touch and hold each installed widget and choose Edit Widget → Preset. Automatic follows the first preset in Widgets. A named preset stays pinned. To keep separate backgrounds, duplicate a preset, name it and replace the photo.
4. Tap the circle, plus or calendar header icon to complete. Tap again to undo. All presets referencing that habit share its history. WidgetKit controls timing. Settings offers Refresh all widgets, Check and repair photos and JSON backup.

## Build

GitHub Actions **Build WidgetTest IPA** runs on push to main or manual dispatch. The macOS runner executes the Swift tests, renders the icon, generates the Xcode project, builds for iPhone without signing, verifies the embedded extension and uploads WidgetTest-IPA. GroupProbe-IPA is the separate ad hoc input used with Sideloadly in device tests. Both need re-signing. Codemagic remains an unsigned fallback. To build locally on macOS with XcodeGen, run `swift Tools/Icon.swift`, `xcodegen generate`, then open WidgetTest.xcodeproj.

## Privacy and continuity

Use non-sensitive test data until device validation passes. Anyone with the same Keychain access group can potentially read the library and widget images. Avoid signing untrusted apps into that group. Export a private backup before changing your signing account, removing the app or re-signing. The JSON includes readable habit history and widget-size images, not full-size photos. Import adds new copies. No network service or Apple credentials are part of this repository.

See [architecture](ARCHITECTURE.md), [design](WIDGET_DESIGN.md) and [device verification](PROGRESS.md).
The simulator check in GitHub Actions uses only synthetic input on a clean device. Its default simulator Keychain tests do not measure Sideloadly sharing. Simulator-checks contains SwiftUI renders of all four designs and separate completion and undo examples.

In a Quad preset, choose Style → Heatmap → Days shown for 1 to 28 days on medium (default 14 × 2). Small and large share a separate count of 1 to 112. Custom grid restores direct control over row and column counts. Medium shows today first. The other sizes show it last. Style → Check buttons → Animate completion controls the animation.
