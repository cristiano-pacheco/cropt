import CroptCore
import SwiftUI

/// How Pins look, in the Advanced tab.
struct PinSettings: View {
  let settings: AppSettings

  var body: some View {
    Section("Pins") {
      LabeledContent("Rounded corners") {
        HStack {
          Slider(value: settings.binding(.pinCornerRadius), in: 0...32, step: 4) {
            Text("Rounded corners")
          }
          .labelsHidden()
          Text(cornerDescription)
            .foregroundStyle(.black)
            .monospacedDigit()
            .frame(width: 50, alignment: .trailing)
        }
      }
      Toggle("Shadow", isOn: settings.binding(.pinHasShadow))
      Toggle("Border", isOn: settings.binding(.pinHasBorder))
      SettingsNote("Open pins change at once. The captured image stays as it is.")
    }
  }

  private var cornerDescription: String {
    let radius = Int(settings[.pinCornerRadius])
    return radius == 0 ? "Square" : "\(radius) pt"
  }
}
