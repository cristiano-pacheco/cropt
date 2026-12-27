import CroptCore
import Testing

@MainActor
@Suite("Starting at login")
struct LoginItemTests {
  private let loginItem = InMemoryLoginItem()
  private let cropt: InMemoryCropt

  init() {
    cropt = InMemoryCropt(loginItem: loginItem)
  }

  private var startAtLogin: StartAtLogin { cropt.controller.startAtLogin }

  @Test("Cropt does not start at login unless the user chooses it")
  func offByDefault() async {
    await cropt.controller.start()

    #expect(startAtLogin.state == .off)
    #expect(loginItem.state == .off)
  }

  @Test("The user can turn it on and off")
  func turnOnAndOff() async {
    await startAtLogin.change(isOn: true)
    #expect(loginItem.state == .on)
    #expect(startAtLogin.state == .on)

    await startAtLogin.change(isOn: false)
    #expect(loginItem.state == .off)
    #expect(startAtLogin.state == .off)
    #expect(cropt.user.messages.isEmpty)
  }

  @Test("It stays on after a restart, because macOS remembers it")
  func kept() async {
    await startAtLogin.change(isOn: true)

    #expect(InMemoryCropt(loginItem: loginItem).controller.startAtLogin.state == .on)
  }

  @Test("A change made in System Settings shows when the user returns to Cropt")
  func changedElsewhere() async {
    await startAtLogin.change(isOn: true)

    loginItem.state = .needsApproval
    startAtLogin.refresh()

    #expect(startAtLogin.state == .needsApproval)
  }

  @Test("When only System Settings can turn it on, Cropt opens it there")
  func needsApproval() async {
    loginItem.state = .needsApproval

    await startAtLogin.change(isOn: true)

    #expect(startAtLogin.state == .needsApproval)
    #expect(loginItem.isSystemSettingsOpen)
    #expect(cropt.user.messages.isEmpty)
  }

  @Test("When macOS refuses, Cropt says so and shows what is true", arguments: [true, false])
  func refused(isOn: Bool) async {
    loginItem.state = isOn ? .off : .on
    startAtLogin.refresh()
    loginItem.refusesChanges = true

    await startAtLogin.change(isOn: isOn)

    #expect(startAtLogin.state == (isOn ? .off : .on))
    #expect(cropt.user.messages.count == 1)
  }
}
