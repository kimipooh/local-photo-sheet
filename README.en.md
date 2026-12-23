# Local Photo Sheet

[日本語](README.md)

A macOS app that arranges 1 to 16 different photos on a single A4 portrait page, then saves the page as a PDF or prints it. Your photos are never sent anywhere, and the original image files are never changed.

- Requires macOS 14 or later (built for the same CPU type as the Mac it was built on)
- Supported images: JPEG, HEIC, and PNG
- Languages: Japanese and English

## Open the app

Unzip `dist/Local-Photo-Sheet-0.4.0-macos.zip`, move `Local Photo Sheet.app` to your Applications folder or another location, and open it. If the ZIP isn't there, build it as described in [Build](#build).

## Change the language

The app follows your macOS language order and uses English if neither Japanese nor English is listed. To change the language for this app only:

1. Quit the app.
2. Open System Settings > General > Language & Region, and find **Applications**.
3. Click **+**, choose Local Photo Sheet and a language, then open the app again.

To try English once without changing any settings, run this in Terminal (adjust the path to where the app is):

```sh
open -n ~/Applications/"Local Photo Sheet.app" --args -AppleLanguages "(en)"
```

## Choose photos

- **Choose Photos…** (⌘O): Pick a folder, then choose from thumbnails. Click to select or deselect, Shift-click to select a range, or use **Select All** (⌘A). Only images directly in the folder are listed.
- **Add Files…** (⇧⌘O), or drop files from Finder: Adds images directly, in file name order.

Photos fill empty slots from left to right, top to bottom. If you select more photos than there are slots, the app tells you how many to deselect.

- Drag one photo onto another to swap them, or onto an empty slot to move it to the end.
- Select a photo and press Delete, or click **Remove Selected**, to remove it.

## Layout and cropping

- **Layout**: 1, 2, 4, 6, 8, 9, 12, or 16 photos per page. Margins are 5 mm and gaps are 3 mm. **Frame size** shows the width × height of each frame. You can't switch to a layout that is too small for the photos already on the sheet.
- **Scaling**:
  - **Fit Entire Photo** shows the whole photo, so it may be smaller than its frame.
  - **Fill Frame** fills the frame and crops the photo evenly around its center.

## Save as PDF

Click **Save as PDF…** (⌘S). The PDF is always one A4 portrait page. When printing it from another app, set the scale to 100%.

## Print on A4

1. Load A4 paper and click **Print…** (⌘P).
2. Choose your printer and set the paper size to **A4**, not a borderless size.
3. Set the media type to match your paper.
4. Make sure the preview shows one page and **Layout Check** shows no warning, then print.

## Known limitations

- Paper is always A4 portrait. US Letter isn't supported.
- The crop position can't be adjusted.
- The sheet isn't saved when you quit. Save a PDF if you want to keep it.
- Printed positions can shift by about 1 mm because of paper feeding.
- Text in system and printer driver panels depends on macOS and the driver.

## Build

Requires Xcode (Swift 5.10 or later).

```sh
scripts/build-app.sh
```

The ZIP is created in `dist/`. See the [Japanese README](README.md) for development details.
