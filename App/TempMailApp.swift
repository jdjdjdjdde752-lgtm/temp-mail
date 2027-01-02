import SwiftUI

enum ThemeMode: String, CaseIterable {
    case system, light, dark
    func label(_ l: L10n) -> String {
        switch self {
        case .system: return l.followSystem
        case .light: return l.light
        case .dark: return l.dark
        }
    }
    var icon: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max.fill"
        case .dark: return "moon.fill"
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

@main struct TempMailApp: App {
    @StateObject private var store = MailStore()
    @StateObject private var language = LanguageManager()
    @AppStorage("themeMode") private var themeMode: ThemeMode = .system
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(language)
                .preferredColorScheme(themeMode.colorScheme)
        }
    }
}
