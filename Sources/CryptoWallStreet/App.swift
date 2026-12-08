import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
  func applicationDidFinishLaunching(_ notification: Notification) {
    if let i = CommandLine.arguments.firstIndex(of: "--snapshot"), i + 1 < CommandLine.arguments.count {
      Snapshot.run(to: URL(fileURLWithPath: CommandLine.arguments[i + 1]))
    }
    // Menu-bar-only: no Dock icon, no app-switcher entry.
    NSApp.setActivationPolicy(.accessory)
  }
}

@main
struct CryptoWallStreetApp: App {
  @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
  @StateObject private var store = MarketStore()
  @AppStorage("pinned") private var pinned = "TSLA"

  private var labelText: String {
    if let s = store.stock(pinned), let p = s.price { return "\(s.ticker) \(Fmt.usd(p))" }
    return "C→WS"
  }

  var body: some Scene {
    MenuBarExtra {
      ContentView(store: store)
        .onAppear { store.start() }
    } label: {
      Text(labelText)
        .monospacedDigit()
    }
    .menuBarExtraStyle(.window)
  }
}

/// `CryptoWallStreet --snapshot out.png`: loads live data, renders the panel offscreen at 2x, exits.
/// Used for the README and the website's Mac section.
@MainActor
enum Snapshot {
  static func run(to url: URL) {
    let store = MarketStore()
    Task { @MainActor in
      for _ in 0..<60 where store.stocks.isEmpty || store.series.count < 10 {
        try? await Task.sleep(nanoseconds: 500_000_000)
      }
      try? await Task.sleep(nanoseconds: 3_000_000_000)
      let r = ImageRenderer(content: ContentView(store: store, snapshot: true))
      r.scale = 2
      if let img = r.nsImage, let tiff = img.tiffRepresentation,
         let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
        try? png.write(to: url)
        print("snapshot: \(store.stocks.count) stocks, \(store.series.count) sparklines -> \(url.path)")
      } else {
        print("snapshot failed")
      }
      exit(0)
    }
  }
}
