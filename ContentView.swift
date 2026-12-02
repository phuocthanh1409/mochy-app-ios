import SwiftUI

struct ContentView: View {
    var body: some View {
        TabView {
            PlaceholderScreen(title: "Home", icon: "house.fill")
                .tabItem { Label("Home", systemImage: "house.fill") }
            PlaceholderScreen(title: "Search", icon: "magnifyingglass")
                .tabItem { Label("Search", systemImage: "magnifyingglass") }
            PlaceholderScreen(title: "Library", icon: "music.note.list")
                .tabItem { Label("Library", systemImage: "music.note.list") }
        }
    }
}

struct PlaceholderScreen: View {
    let title: String
    let icon: String

    var body: some View {
        NavigationView {
            VStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 48))
                Text(title)
                    .font(.title2)
                Text("Coming soon")
                    .foregroundColor(.secondary)
            }
            .navigationTitle(title)
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
}
