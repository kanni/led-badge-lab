import SwiftUI

@main
struct LEDLabApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

struct ContentView: View {
    @StateObject private var sender = BadgeSender()

    var body: some View {
        // The page stays below the status bar and notch, so its sticky header does too.
        // The page's own colour fills the area behind them.
        LabWebView(sender: sender)
            .ignoresSafeArea(.container, edges: .bottom)
            .ignoresSafeArea(.keyboard)
            .background(Color("PageBackground").ignoresSafeArea())
            .sheet(isPresented: $sender.isChoosing, onDismiss: { sender.pickerDismissed() }) {
                BadgePickerView(sender: sender)
            }
    }
}
