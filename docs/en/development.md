# Development

**English** | [日本語](../ja/development.md) | [Back to README](../../README.md)

## Requirements

- A Mac with Apple silicon, running macOS 14 or later
- Xcode with Swift 5.10 or later

There are no third-party dependencies.

## Build

```sh
scripts/build-app.sh
```

The app is built in `~/Library/Caches/local-photo-sheet-build/`, and a checked ZIP is written to `dist/`. Build files are kept outside the repository so that cloud storage doesn't sync them. Set `BUILD_ROOT` to use another location. The script removes debug information, which contains paths from the build machine, from the packaged app. It then ad hoc signs the app, and stops if the result isn't arm64.

To open your build in a specific language without changing any settings:

```sh
open -n ~/Library/Caches/local-photo-sheet-build/"Local Photo Sheet.app" --args -AppleLanguages "(en)"
```

## Test

```sh
B=~/Library/Caches/local-photo-sheet-build/dev
swift test --scratch-path "$B"
```

`sheet-tool` makes numbered test images and PDFs for checking a printer:

```sh
swift run --scratch-path "$B" sheet-tool make-images dist/test-images      # add a number for more than 8 images
swift run --scratch-path "$B" sheet-tool make-pdf fit dist/trial-fit.pdf dist/test-images/*
swift run --scratch-path "$B" sheet-tool make-pdf fill:16 dist/trial-16.pdf dist/test-images/*      # fit or fill, then photos per page
```

## Source layout

- `Sources/PhotoSheetCore`: layout, image loading, selection rules, drawing, PDF, and printing. The preview and the output share `SheetRenderer`. `ThumbnailStore` images are used only in the Choose Photos window.
- `Sources/LocalPhotoSheet`: windows and user actions.
- `Sources/sheet-tool`: the development command shown above.
- `Resources/*.lproj`: interface text. The Japanese source text is the key, and English plurals are in `Localizable.stringsdict`. `LocalizationTests` finds missing and unused keys.
- `Resources/AppIcon.svg`: the original icon artwork. After editing it, run `scripts/make-icon.sh` to rebuild `AppIcon.icns`.

Paper size, margins, gaps, and grids are defined in `SheetPreset`. The available layouts are listed in `SheetPreset.all`.

The icon and the sample pictures in the screenshots were made for this project and are covered by the same [MIT License](../../LICENSE).

## Release files

1. Update `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist` and add the changes to `CHANGELOG.md`.
2. Commit everything, then run:

   ```sh
   scripts/archive-release.sh
   ```

   The script stops if there are uncommitted changes. It builds the app, checks the ZIP, and stores it with `SHA256SUMS` in `releases/v<version>/`, which Git ignores. It never overwrites a stored version.
3. Create the tag `v<version>` on the exact commit that was built. The script records that commit in `releases/README.md`.
4. Attach the app ZIP and `SHA256SUMS` from the same folder to the GitHub release for that tag.
