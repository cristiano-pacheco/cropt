import Foundation
import SwiftUI

/// The About tab.
struct AboutSettings: View {
  var body: some View {
    SettingsPage {
      SettingsSection {
        LabeledContent("Cropt") { value("Version \(version)") }
        LabeledContent("Created by") { value("Cristiano Pacheco") }
        LabeledContent("Licence") { value("Apache License 2.0") }
        if let repository = URL(string: "https://github.com/cristiano-pacheco/cropt") {
          LabeledContent("Source code") {
            // macOS opens it in the browser. Cropt itself has no access to the network.
            Link("github.com/cristiano-pacheco/cropt", destination: repository)
              .foregroundStyle(DesignColor.accent)
          }
        }
      }
      SettingsSection {
        SettingsNote("Cropt never connects to the internet. The link opens in your browser.")
      }
    }
  }

  private func value(_ text: String) -> some View {
    Text(text).foregroundStyle(DesignColor.textSecondary).textSelection(.enabled)
  }

  /// From `Info.plist`, as in "1.2.0 (7)".
  private var version: String {
    let info = Bundle.main.infoDictionary
    guard let version = info?["CFBundleShortVersionString"] as? String,
      let build = info?["CFBundleVersion"] as? String
    else { return "unknown" }
    return "\(version) (\(build))"
  }
}
