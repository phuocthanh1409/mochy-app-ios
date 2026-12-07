import SwiftUI

struct ContentView: View {
    @AppStorage("mochy.accentColor") private var accentHex = "8B5CF6"

    private var accentColor: Color {
        Color(
            red: Double(Int(accentHex.prefix(2), radix: 16) ?? 139) / 255,
            green: Double(Int(accentHex.dropFirst(2).prefix(2), radix: 16) ?? 92) / 255,
            blue: Double(Int(accentHex.suffix(2), radix: 16) ?? 246) / 255
        )
    }

    var body: some View {
        TabView {
            HomeView()
                .tabItem {
                    Label("Home", systemImage: "house.fill")
                }

            SearchView()
                .tabItem {
                    Label("Tìm kiếm", systemImage: "magnifyingglass")
                }

            LibraryView()
                .tabItem {
                    Label("Thư viện", systemImage: "music.note.list")
                }

            SettingsView()
                .tabItem {
                    Label("Cài đặt", systemImage: "slider.horizontal.3")
                }
        }
        .accentColor(accentColor)
        .preferredColorScheme(.dark)
    }
}
