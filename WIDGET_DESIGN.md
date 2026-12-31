# Dayframe widget design

The prior visual references are unavailable. These implementations are provisional.

- Classic has a left streak and optional flame, centered name and a trailing interactive control. The nominal streak width defaults to 18% and adjusts from 10% to 30%. Small widths use minimums for legibility.
- Quad Heatmap keeps a stable two-by-two grid. Empty slots stay open. All day indicators are sharp-cornered squares. One side length fits the whole grid and extra space is divided evenly between cells. The completion control stays in the header. Medium defaults to 7 columns by 4 rows. Small and large default to 6 columns by 3 rows. Set three to fourteen columns and one to eight rows. Medium starts with today at top left, followed by yesterday and earlier days, left to right by row. Small and large finish with today at bottom right. Days shown can also set 1 through 28 days on medium, with separate settings for the other sizes up to 112 days. Automatic rows are balanced and fill the available width. Each habit has its own completion control.
- Small, medium and large share geometry-based drawing. The in-app preview uses representative dimensions. Pin a saved preset in each widget. Duplicate a preset to vary styling independently.
- Static, edge-to-edge photo with pan, zoom, brightness and blur. Neutral adjustments by default. Optional shadow. Separate controls for text, accent, divider, background, empty heatmap colors and opacities. No mandatory photo overlay. Animate completion controls the short fill transition for today, the checkmark and streak effects. Reduce Motion disables these custom effects. WidgetKit controls presentation.
- First habit is the accessory surface and omits photos. Validate both surfaces on the intended phone.
