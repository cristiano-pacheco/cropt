# Settings

## Add a setting

1. Name it in CroptCore, in an extension of `SettingKey`:

   ```swift
   extension SettingKey where Value == Bool {
     /// Whether a Window Capture includes the shadow.
     public static var includesShadow: Self { Self("includesShadow", default: true) }
   }
   ```

2. Read it where it matters: `settings[.includesShadow]`. It is kept across restarts by itself.
3. Add a control to its tab in `Sources/CroptApp/Settings`: `Toggle("Include the shadow", isOn: settings.binding(.includesShadow))`. A new tab is a new file and a line in `SettingsTabs.swift`.

When something already on screen must follow the setting, do that in `AppController.applySettings`. A view that reads the setting while it draws, as `PinView.updateLayer` does, follows it by itself.

## Why some defaults are what they are

| Setting | At first | Why |
| --- | --- | --- |
| Start at login | Off | Cropt never becomes a login item without being asked. |
| Icon in the menu bar | On | It is how a new user finds Cropt. |
| Sound after each capture | On | macOS does the same. With a Self-Timer, it says when the capture happened. |
| Corner of the thumbnails | Bottom left | Chosen by the maintainer. |
| Close after copying, saving or dropping | On | The user is done then, and can bring it back for an hour. |
| Offer copies to your other Apple devices | Off | A Capture can hold passwords, so it leaves the Mac only when the user says so. |
| Tool, colour and size in the Editor | The last ones used, first Arrow, red, Medium | Choosing the tool again would cost a click in every edit. The Board shares the colours and sizes, so a choice there also counts for the next Editor. It always starts with Select, because its images are moved first. |
| Layout of the Board | The last one chosen, first Grid | The next images then arrive as the user likes them. The background starts white each time, because it depends on where the image goes. |
| Outline and shadow on marks | On | They keep a red arrow visible on red. |

## Settings that need more than a control

- **Start at login.** macOS keeps it, because the user can also change it in System Settings. Cropt reads it again whenever one of its windows gets the keyboard. Once it is off in System Settings, no app can turn it on, so the switch shows a button that opens the right place. Tests use `InMemoryLoginItem`; only a person tries the real switch.
- **Hidden menu bar icon.** The first time, a message explains how to open the settings without it. Opening Cropt then shows them, except at login, because nobody asked for a window. The General tab has a button to quit. The Self-Timer starts only from that menu until the user gives it a shortcut.
- **Sound.** Cropt plays `Pop`, which comes with macOS, once the image is ready. Cancelled and failed captures are silent. Use only sounds that come with macOS.
- **How the Editor starts.** `RememberedStyle` keeps the tool, and the colour, step and style of each kind. "Start with" can fix the tool. Leaving a tool with Escape does not count as choosing Select. A colour or size chosen in the settings counts for every kind again.
- **Height of a tab.** A tab is as tall as its content, up to the height of the smallest display. Beyond that it scrolls.
