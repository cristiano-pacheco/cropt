import CroptCore
import SwiftUI

/// The Shortcuts tab.
struct ShortcutsSettings: View {
  let shortcuts: CaptureShortcuts

  @State private var recorder = KeyRecorder()
  /// Changes with the keyboard layout, so that the names of the keys are read again.
  @State private var layoutChanges = 0

  var body: some View {
    Form {
      Section("Capture") {
        ForEach(CaptureMode.allCases, id: \.self) { mode in
          ShortcutRow(shortcuts: shortcuts, mode: mode)
        }
        .id(layoutChanges)
      }
      Section {
        HStack {
          SettingsNote(
            "These work while any app is in front. The menu of the menu bar icon does the same.")
          Spacer()
          Button("Restore Defaults") { shortcuts.restoreDefaults() }
        }
      }
    }
    .onChange(of: shortcuts.recordingMode) { _, mode in
      if mode == nil {
        recorder.stop()
      } else {
        recorder.start { shortcuts.record($0) }
      }
    }
    // Cropt must not wait for keys, and keep every shortcut silent, once the user looks elsewhere.
    .onDisappear(perform: stopRecording)
    .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
      stopRecording()
    }
    .onReceive(
      NotificationCenter.default.publisher(
        for: NSTextInputContext.keyboardSelectionDidChangeNotification)
    ) { _ in layoutChanges += 1 }
  }

  private func stopRecording() {
    shortcuts.stopRecording()
    // Here too, because SwiftUI may not call `onChange` once this tab is off screen, and the
    // recorder would keep taking every key.
    recorder.stop()
  }
}

/// The shortcut of one Capture Mode.
private struct ShortcutRow: View {
  let shortcuts: CaptureShortcuts
  let mode: CaptureMode

  var body: some View {
    let isRecording = shortcuts.recordingMode == mode
    let name = shortcuts.name(for: mode)
    VStack(alignment: .leading, spacing: 6) {
      LabeledContent(mode.title) {
        HStack {
          Button(isRecording ? "Cancel" : name ?? "Add Shortcut") {
            if isRecording { shortcuts.stopRecording() } else { shortcuts.startRecording(mode) }
          }
          .accessibilityLabel(
            isRecording ? "Cancel" : "Shortcut for \(mode.title): \(name ?? "none")")
          if name != nil {
            Button("Remove") { shortcuts.remove(mode) }
              .accessibilityLabel("Remove the shortcut for \(mode.title)")
          }
        }
      }
      if isRecording {
        SettingsNote("Press the new keys now, or Escape to keep things as they are.")
      }
      if let note = shortcuts.note(for: mode) {
        Label(note, systemImage: "exclamationmark.triangle")
          .foregroundStyle(Color(red: 0.6, green: 0.1, blue: 0.05))
      }
    }
  }
}
