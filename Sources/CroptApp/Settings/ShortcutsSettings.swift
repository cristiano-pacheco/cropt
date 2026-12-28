import CroptCore
import SwiftUI

/// The Shortcuts tab.
struct ShortcutsSettings: View {
  let shortcuts: CaptureShortcuts

  @State private var recorder = KeyRecorder()
  /// Changes with the keyboard layout, so that the names of the keys are read again.
  @State private var layoutChanges = 0

  var body: some View {
    SettingsPage {
      SettingsSection("Capture") {
        rows(CaptureStart.allCases.filter { !$0.usesSelfTimer })
      }
      SettingsSection("Self-Timer") {
        rows(CaptureStart.allCases.filter(\.usesSelfTimer))
      }
      SettingsSection {
        HStack {
          SettingsNote(
            "These work while any app is in front. The menu of the menu bar icon does the same.")
          Spacer()
          PillButton(title: "Restore Defaults") { shortcuts.restoreDefaults() }
        }
      }
    }
    .onChange(of: shortcuts.recording) { _, recording in
      if recording == nil {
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

  private func rows(_ starts: [CaptureStart]) -> some View {
    ForEach(starts, id: \.self) { start in
      ShortcutRow(shortcuts: shortcuts, start: start)
    }
    .id(layoutChanges)
  }

  private func stopRecording() {
    shortcuts.stopRecording()
    // Here too, because SwiftUI may not call `onChange` once this tab is off screen, and the
    // recorder would keep taking every key.
    recorder.stop()
  }
}

/// The shortcut that starts one kind of Capture.
private struct ShortcutRow: View {
  let shortcuts: CaptureShortcuts
  let start: CaptureStart

  var body: some View {
    let isRecording = shortcuts.recording == start
    let name = shortcuts.name(for: start)
    VStack(alignment: .leading, spacing: 6) {
      LabeledContent(start.title) {
        HStack(spacing: Metrics.Space.small) {
          Button(isRecording ? "Cancel" : name ?? "Add Shortcut") {
            if isRecording { shortcuts.stopRecording() } else { shortcuts.startRecording(start) }
          }
          .buttonStyle(PillButtonStyle())
          .accessibilityLabel(
            isRecording ? "Cancel" : "Shortcut for \(start.title): \(name ?? "none")")
          if name != nil {
            Button("Remove") { shortcuts.remove(start) }
              .buttonStyle(PillButtonStyle())
              .accessibilityLabel("Remove the shortcut for \(start.title)")
          }
        }
      }
      if isRecording {
        SettingsNote("Press the new keys now, or Escape to keep things as they are.")
      }
      if let note = shortcuts.note(for: start) {
        SettingsWarning(note)
      }
    }
  }
}
