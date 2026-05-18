import SwiftUI

@main
struct WhisperKeyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        // Use Settings scene to avoid showing a main window
        Settings {
            SettingsView()
        }
    }
}
