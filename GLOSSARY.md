# Cropt

A macOS app that takes screenshots and annotates them, so they are easier to share and to understand.

## Language

### Capturing

**Capture**:
The still image produced by one use of a **Capture Mode**, before any editing.
_Avoid_: Screenshot, shot, print, recording. The one exception is the **Screenshots** tab of the settings, a name users know from other apps.

**Capture Mode**:
The way the user chooses what to capture: **Area Capture**, **Window Capture** or **Scrolling Capture**.
_Avoid_: Capture type, tool

**Area Capture**:
A **Capture** of a rectangle the user drags on a display.
_Avoid_: Region, selection capture

**Window Capture**:
A **Capture** of a single window the user picks, without what is in front of or behind it.
_Avoid_: App capture

**Scrolling Capture**:
A **Capture** taller than its on-screen area, joined from what appears while the user scrolls.
_Avoid_: Long screenshot, full-page capture

**Self-Timer**:
A delay between choosing what to capture and taking the **Capture**.
_Avoid_: Delay, countdown

**Frozen Screen**:
A still image of the displays shown while the user selects, so moving content can be captured.
_Avoid_: Paused screen

### After a capture

**Quick Access**:
The stack of **Thumbnails** in a corner of the screen.
_Avoid_: Overlay, tray, history

**Thumbnail**:
The small floating preview of one **Capture** in **Quick Access**, carrying the actions the user can take on it.
_Avoid_: Popup, notification

**Receipt**:
The slip that takes the place of a **Thumbnail** for a few seconds after it left, and brings it back.
_Avoid_: Toast, notification

**Recently Closed**:
The last **Captures** the user closed, which can be brought back with their edits.
_Avoid_: History, trash

**Pin**:
An image kept floating above all other windows.
_Avoid_: Sticker, floating screenshot

**After-Capture Action**:
Something the user has chosen to happen automatically after every **Capture**.
_Avoid_: Automation, hook

### Editing

**Editor**:
The window where one **Capture** is cropped and annotated.
_Avoid_: Annotate tool, canvas. The one exception is the **Annotate** tab of the settings, which holds how an **Editor** starts.

**Annotation**:
An object placed over a **Capture** in the **Editor**, or on the **Board**, which can be changed as long as Cropt has the **Capture** or the **Board**.
_Avoid_: Layer, markup, drawing

**Redaction**:
An **Annotation** that hides what is beneath it by blurring or pixelating.
_Avoid_: Censor, mask

**Counter**:
An **Annotation** showing a number that follows on from the previous **Counter**.
_Avoid_: Step, badge

**Spotlight**:
An **Annotation** that keeps one area clear and darkens the rest of the image.
_Avoid_: Focus, dim

**Board**:
A free surface where the user arranges several images, from Cropt or from elsewhere, into one **Export**.
_Avoid_: Canvas, collage, guide, artboard

**Export**:
The flat image, with crop and **Annotations** applied, that leaves the app by copy, save or drag.
_Avoid_: Output, render
