# Privacy Policy

**Sudoku - Offline & Ad-Free**

_Last updated: 16 December 2026_

## Overview

This app is designed to work entirely offline. It does not collect, store, transmit, or share any personal data whatsoever.

## Data Collection

**We collect nothing.** Specifically:

- No personal information
- No usage analytics or telemetry
- No crash reports
- No cookies or tracking identifiers
- No advertising data
- No location data

## Internet Access

The app does not require or use an internet connection, and on Android it does not request the internet permission at all. All features work fully offline.

## Camera Permission

The app requests camera access solely for scanning QR codes printed on exported puzzle PDFs. Camera frames are decoded on your device by the open-source zxing-cpp library and are never stored, recorded, or transmitted. Audio is never recorded. You can also open a QR code from an image file, or type or paste a puzzle code, without granting camera access.

## Local Storage

Game data (saved puzzles, bookmarks, statistics, training scores, and settings) is stored locally on your device. The app itself never sends it anywhere. The command-line version keeps its save and statistics files in your user data folder (for example `~/.local/share/sudoku` on Linux). Game data leaves your device only in these cases:

- **Export and share.** When you use the in-app export feature, the app saves a file to a location you choose. When you share a puzzle, the image goes only to the app you pick in the system share sheet.
- **Your operating system's backup.** On Android, the system's backup service may copy the app's game data to your Google account backup, and to a new phone when you transfer your data to it, so your progress survives a reinstall or a new device. This is done by Android, not by the app, under your Google account, and you can turn it off in your device's system settings (Settings → System → Backup on most devices). On iPhone, iPad and Mac, the app's data is included in iCloud, Finder or Time Machine backups in the same way if you use them. The app has no access to these backups and the developer never receives them.

## Third-Party Services

The app uses no third-party services or APIs, and no third-party SDKs that collect data. There are no ads, no analytics platforms, no crash reporting, and no external network calls of any kind. The open-source libraries compiled into the app (for example zxing-cpp for QR codes) run entirely on your device and do not access the network.

## Children's Privacy

The app does not collect data from anyone, including children. It is safe for use by all ages.

## Changes to This Policy

If this policy is updated, the changes will be reflected in this document with an updated date. Since the app collects no data, meaningful changes are unlikely.

## Contact

If you have questions about this privacy policy, you can open an issue on the [GitHub repository](https://github.com/vivekg7/sudoku/).

## Source Code

This app is open source under the GPLv3 license. You can verify all claims in this policy by reviewing the source code.
