# WidgetTest V2

Native iOS 17+ technical validation. Push main or run Build WidgetTest IPA manually. GitHub Actions uses XcodeGen and an unsigned Release build, checks the embedded extension and uploads WidgetTest-IPA. GroupProbe-IPA is a separate ad hoc test input for Sideloadly. Neither artifact is provisioned for direct installation. Codemagic remains an unsigned fallback.

Follow [device checks](PROGRESS.md) and review [storage assumptions](ARCHITECTURE.md). Build 3 checks both signed XML entitlement lists locally and tries a unique shared renamed group. It reuses the original CounterTest kind for Habit V2 and keeps Static test. Existing counters should display the habit after refresh. The counter value is left untouched. Both gallery entries carry a build label. The final Classic and Quad designs await device validation and reference recovery.
