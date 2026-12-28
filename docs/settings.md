# Settings

The choices behind the settings that the code alone does not explain. [exports.md](exports.md) covers those about images and files.

| Setting | At first | Why |
| --- | --- | --- |
| Start at login | Off | Cropt never becomes a login item without being asked. |
| Icon in the menu bar | On | It is how a new user finds Cropt. |
| Sound after each capture | On | macOS does the same. With a Self-Timer, the sound says when the capture happened. |
| Corner of the thumbnails | Bottom left | Chosen by the maintainer. |
| Size of the thumbnails | Medium | |
| Close after copying, saving or dropping | On | The user is done with the Capture then. It can be brought back for an hour. |
| Tool, colour and size of marks in the Editor | The last ones used. The first time: Arrow, red, Medium | Choosing the tool again would cost a click in every edit. Something drawn by accident is one click on Undo. |
| Outline and shadow on marks | On | They keep a red arrow visible on red. On a light page they hardly show. |

## Start at login

macOS keeps this setting, not Cropt, because the user can also change it in System Settings. Cropt reads it again whenever one of its windows gets the keyboard. Once the user turns it off in System Settings, macOS does not let an app turn it on. The switch then shows as off, with a button that opens the right place.

`SMAppService` needs no permission and no entitlement. Tests use `InMemoryLoginItem`. Only a person should try the real switch.

## Hidden menu bar icon

The first time the user hides the icon, a message explains how to open the settings without it. After that, hiding it asks nothing.

Without the icon, opening Cropt shows the settings, whether it was already running or not. A start at login is the exception, because nobody asked for a window then. Opening Cropt again also brings open Editors forward, behind the settings. The General tab has a button to quit, since the menu is gone.

The Self-Timer is only in that menu at first, so the message says how to add shortcuts for it. They are optional: few people need them, and every global shortcut takes keys from other apps.

## Sound

There is one sound, `Pop`, which comes with macOS. Cropt plays it once the image is ready and before any question about its name. Cancelled and failed captures are silent. Never add sounds from another app.

## How the Editor starts

What the user chooses in an Editor is how the next one opens: the tool, and the colour, size and style of each kind. `RememberedStyle` holds them. "Start with" can fix the tool. Leaving a tool with Escape does not count as choosing Select. A colour or size chosen in the settings counts for every kind again. The size is a step, such as Medium, and not a number of pixels: `MarkScale` turns it into pixels for each image and each kind. An Annotation keeps the pixels, and also whether it has an outline. Kinds with an `ownColor` start with that colour.

The Annotate tab offers the tools in `EditorTool.groups`, so a new tool appears there by itself. Crop is left out, because it is needed only now and then and has to be left again before anything else. Another tool like that sets `canStart` to `false`.

## Height of the tabs

A tab is as tall as its content, up to the height of the smallest display connected. From there on it scrolls.
