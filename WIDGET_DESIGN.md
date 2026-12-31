# Dayframe widget design

The app and the extension share the same four layouts.

- Classic has a left streak and optional flame, centered name and a trailing interactive control. The nominal streak width defaults to 18% and adjusts from 10% to 30%. Small widths use minimums for legibility.
- Quad Heatmap has four fixed slots. Each habit has a completion control above square days with equal horizontal and vertical gaps. Medium defaults to two rows of fourteen and runs from today at top left backwards. Choose 1–28 days. Small and large share a separate 1–112 day count and end with today at bottom right.
- Siste 4 måneder shows one habit in four Monday-first calendar blocks. A dot marks today until it is complete. Tap the icon to the left of the habit name to complete or undo today.
- Alle vaner shows up to three habits in the saved order. The fraction counts only the displayed habits completed today. A plus completes the row and the checkmark undoes it.
- Small, medium and large share geometry-based drawing. The in-app preview uses representative dimensions. Pin a saved preset in each widget. Duplicate a preset to vary styling independently.
- Static, edge-to-edge photo with pan, zoom, brightness and blur. Neutral adjustments by default. Optional shadow. Separate controls for text, accent, divider, background, empty heatmap colors and opacities. No mandatory photo overlay. Animate completion controls the short fill transition for today, the checkmark and streak effects. Reduce Motion disables these custom effects. WidgetKit controls presentation.
- First habit is the accessory surface and omits photos. Validate both surfaces on the intended phone.

## Medium reference details

Preserve the dark backgrounds and the Norwegian labels for presets without a photo. The four-month design uses a left title icon, a single header divider, short month names, slightly rounded square cells and a white dot for an open day today. The list uses a tray icon, a right-aligned completion total, a left streak column, an inset panel, dashed separators and outlined plus controls. A selected photo replaces the built-in surface including the translucent list panel. Keep the crop static when a habit changes. Sample screenshots in CI contain only synthetic habits and images.
