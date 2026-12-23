# Setup

**English** | [日本語](../ja/setup.md) | [Back to README](../../README.md)

## Requirements

- A Mac with Apple silicon (arm64). There is no Intel or universal version.
- macOS 14 or later. Version 1.0.0 has been run on macOS 27.3; other versions haven't been tested on a real Mac.

## Download and verify

1. Open [GitHub Releases](https://github.com/kimipooh/local-photo-sheet/releases) and choose the version you want.
2. Under **Assets**, download these two files to the same folder:
   - `Local-Photo-Sheet-1.0.0-macos.zip` (the app; the number changes with each version)
   - `SHA256SUMS`

   The files named **Source code (zip)** and **Source code (tar.gz)** are for developers and don't contain the app.
3. In Terminal, go to that folder and check the ZIP. For example, if the files are in Downloads:

   ```sh
   cd ~/Downloads
   shasum -a 256 -c SHA256SUMS
   ```

   The file is intact if you see `Local-Photo-Sheet-1.0.0-macos.zip: OK`. If you see `FAILED`, don't open the app. Delete the download and try again.

Safari may unzip the file automatically, which leaves no ZIP to check. If that happens, turn off **Open "safe" files after downloading** in Safari's General settings and download it again.

## Install

1. Double-click the ZIP to unzip it.
2. Move `Local Photo Sheet.app` to `/Applications/`, or to `~/Applications/` if you want it only for your own account.

## Open the app for the first time

Local Photo Sheet isn't signed with an Apple Developer ID and isn't notarized by Apple. It has only an ad hoc signature, which doesn't identify the developer. For this reason, macOS may block it the first time.

1. Open `Local Photo Sheet.app` once from Finder. If it opens, you're done.
2. If macOS blocks the app because it can't verify the developer, close the message. Check that you downloaded the app from the Releases page above and that the checksum matched. Continue only if you trust the app.
3. Open **System Settings > Privacy & Security** and scroll down. If **Open Anyway** is shown for Local Photo Sheet, click it and confirm.

Don't open the app if macOS says it is damaged or contains malware. Delete it, download it again from the Releases page, and check it again. If the message comes back, don't use that copy.

Apple explains these messages in [Safely open apps on your Mac](https://support.apple.com/en-us/102445).

## Update

1. Quit Local Photo Sheet. The current sheet isn't saved, so save a PDF first if you need it.
2. Download, verify, and unzip the new version as described above.
3. Replace the old `Local Photo Sheet.app` with the new one. macOS may ask you to approve the app again.

There are no settings or data to move. To go back, replace the app with the earlier version in the same way. To uninstall, move the app to the Trash.

## If the app doesn't open

| Problem | What to do |
|---|---|
| **Open Anyway** isn't shown | Try to open the app from Finder again, then return to Privacy & Security. On a Mac managed by your organization, the option may be unavailable; ask your administrator. |
| macOS says the app isn't supported on this Mac | Check that your Mac has Apple silicon. |
| macOS says you need a newer version | Update to macOS 14 or later. |
| macOS says the app is damaged or is malware | Don't open it. See [Open the app for the first time](#open-the-app-for-the-first-time). |

Next: [Usage](usage.md)
