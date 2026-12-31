# WidgetTest V2

Native iOS 17+ technical validation. Push main or run Build WidgetTest IPA manually. GitHub Actions uses XcodeGen and an unsigned Release build, checks the embedded extension and uploads WidgetTest-IPA. GroupProbe-IPA is a separate ad hoc test input for Sideloadly. Neither artifact is provisioned for direct installation. Codemagic remains an unsigned fallback.

Follow [device checks](PROGRESS.md) and review [storage assumptions](ARCHITECTURE.md). Keep both original widgets for comparison. Habit V2 is the new test. The final Classic and Quad designs await device validation and reference recovery.
