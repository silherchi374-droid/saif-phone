import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        TabView {
            KeypadView()
                .tabItem { Label("لوحة المفاتيح", systemImage: "circle.grid.3x3.fill") }
            RecentsView()
                .tabItem { Label("الأخيرة", systemImage: "clock.fill") }
            ContactsView()
                .tabItem { Label("جهات الاتصال", systemImage: "person.2.fill") }
            CommandsView()
                .tabItem { Label("الأوامر", systemImage: "terminal.fill") }
            SettingsView()
                .tabItem { Label("الإعدادات", systemImage: "gearshape.fill") }
        }
        .fullScreenCover(item: $appState.activeCall) { _ in
            CallView()
        }
    }
}
