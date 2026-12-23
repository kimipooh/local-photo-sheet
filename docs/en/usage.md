# Usage

**English** | [日本語](../ja/usage.md) | [Back to README](../../README.md)

## How it works

```mermaid
flowchart LR
    A["Original photos"] --> B["Choose from thumbnails"]
    A --> C["Drop or add files directly"]
    B --> D["Arrange and preview on the sheet"]
    C --> D
    D --> E["Print"]
    D --> F["Save as PDF"]
```

The app only reads your original files. See [How your photos are handled](#how-your-photos-are-handled) for details.

## Choose photos

Photos fill the empty frames from left to right, top to bottom.

### From thumbnails

Click **Choose Photos…** (⌘O) and pick a folder. The app lists the JPEG, HEIC, and PNG images directly in that folder, in file name order. Images in subfolders aren't listed.

![Choose Photos window with five of twelve sample photos selected and numbered](../images/picker-en.png)

- **Click** a photo to select or deselect it. **Shift-click** to select a range.
- **Select All** (⌘A) and **Deselect All** apply to the whole folder, including photos you've scrolled past.
- Use the slider to change the thumbnail size. Your selection is kept.
- **Change Folder…** opens another folder and clears any selection you haven't added.

The number on each selected photo is the frame it will fill. Photos are added in the order shown, not the order you clicked. If you select more photos than there are empty frames, the app tells you how many to deselect. Photos already on the sheet and images that can't be read are marked and can't be selected.

### Directly

Drop image files from Finder onto the sheet, or click **Add Files…** (⇧⌘O). They are added in file name order. If there are too many, the app asks whether to add only the first ones that fit.

## Arrange photos

- **Swap**: drag one photo onto another.
- **Move to the end**: drag a photo onto an empty frame.
- **Remove**: select a photo and press Delete, or click **Remove Selected**.
- **Remove everything**: click **Clear Sheet**. The layout stays the same.

## Choose a layout

Use **Layout** to set the number of photos per page. You can change it at any time, and the photos keep their order. You can't switch to a layout that is too small for the photos already on the sheet.

Every layout is one A4 portrait page with 5 mm margins and 3 mm gaps.

| Photos | Columns × rows | Frame size (approx.) |
|---:|:---:|---:|
| 1 | 1 × 1 | 200 × 287 mm |
| 2 | 1 × 2 | 200 × 142 mm |
| 4 | 2 × 2 | 98.5 × 142 mm |
| 6 | 2 × 3 | 98.5 × 93.7 mm |
| 8 | 2 × 4 | 98.5 × 69.5 mm |
| 9 | 3 × 3 | 64.7 × 93.7 mm |
| 12 | 3 × 4 | 64.7 × 69.5 mm |
| 16 | 4 × 4 | 47.8 × 69.5 mm |

## Fit or fill

**Scaling** applies to every photo on the sheet.

- **Fit Entire Photo** shows the whole photo without cropping. If its shape differs from the frame, blank space is left on two sides.
- **Fill Frame** fills the frame completely. The center of the photo is kept, and the parts that extend past the frame are cropped.

Neither option stretches the photo.

## Print

1. Load A4 paper and click **Print…** (⌘P).
2. Choose your printer and set the paper size to **A4**. Don't choose a borderless size, because it can enlarge the page.
3. Set the media type to match your paper, and keep the scale at 100%.
4. Make sure the preview shows one page and **Layout Check** shows no warning, then print.

**Layout Check** warns you if the paper isn't A4 portrait, the scale isn't 100%, or the frames extend past the printer's printable area. To check the result, print with **Fill Frame** and measure the margins and frames with a ruler. Paper feeding can shift the result by about 1 mm.

## Save as PDF

Click **Save as PDF…** (⌘S). The PDF is always one A4 portrait page. When you print it from another app, set the scale to 100%.

## How your photos are handled

- **Original files**: the app opens them only to read them. It never edits, moves, or deletes them. When you add a photo, the app keeps a copy of its data in memory, so moving the original afterward doesn't affect the sheet.
- **Thumbnails and preview**: these are smaller images made only for the screen.
- **Printing and PDF**: these use the photo at its original resolution, not the thumbnails.
- **Network**: the app has no upload feature and doesn't send photos to any online service. If you use a network printer, macOS sends the page to that printer. If you save the PDF in a folder synced by a service such as iCloud Drive, that service uploads the PDF.

## Change the language

The app follows your macOS language order and uses English if neither English nor Japanese is listed. To change the language for this app only, quit it, open **System Settings > General > Language & Region**, click **+** under **Applications**, and choose Local Photo Sheet and a language.

## Limitations

- Paper is always A4 portrait, one page. US Letter isn't supported.
- The crop position can't be adjusted.
- The sheet isn't saved when you quit. Save a PDF if you want to keep it.
- Text in system and printer panels depends on macOS and the printer driver.
