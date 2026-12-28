import CroptCore
import SwiftUI

/// The part of the Advanced tab that decides how Pins look.
struct PinSettingsSection: View {
  let settings: AppSettings

  var body: some View {
    SettingsSection("Pins") {
      LabeledContent("Rounded corners") {
        HStack {
          Slider(value: settings.binding(.pinCornerRadius), in: 0...32, step: 4) {
            Text("Rounded corners")
          }
          .labelsHidden()
          .frame(width: 180)
          Text(cornerDescription)
            .foregroundStyle(DesignColor.textSecondary)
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
