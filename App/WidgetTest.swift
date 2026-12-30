import SwiftUI
@main struct WidgetTestApp: App {
    var body: some Scene {
        WindowGroup {
            VStack(spacing: 20) {
                Image(systemName: "checkmark.seal").font(.system(size: 60))
                Text("WidgetTest").font(.largeTitle.bold())
                Text("App installation successful.")
                Text("Add WidgetTest from the Home Screen or Lock Screen widget picker.").multilineTextAlignment(.center)
                Text("The interactive widget stores its counter locally in the extension, without App Groups.").font(.footnote).foregroundStyle(.secondary)
            }.padding(30)
        }
    }
}
