import CroptCore
import SwiftUI

/// The proportions and the size of the crop.
struct CropOptions: View {
  let editor: Editor

  var body: some View {
    HStack(spacing: 8) {
      Picker(
        "Proportions",
        selection: Binding(
          get: { editor.content.cropRatio }, set: { editor.chooseCropRatio($0) })
      ) {
        ForEach(CropRatio.allCases) { Text($0.title).tag($0) }
      }
      .labelsHidden()
      .fixedSize()
      .help("Proportions of the crop")
      Text(verbatim: "\(Int(editor.content.crop.width)) × \(Int(editor.content.crop.height))")
        .monospacedDigit()
        .fixedSize()
        .accessibilityLabel("Size of the crop in pixels")
      Button("Reset") { editor.resetCrop() }
        .help("Show the whole image again")
        .disabled(editor.content.crop == editor.renderer.imageBounds)
    }
  }
}
