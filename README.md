# OldScanner — Canon DR-P215 / P-215II Scanner for macOS

A native SwiftUI macOS app to scan documents using Canon DR-series scanners
(DR-P215, P-215II, and other models supported by the SANE `canon_dr` backend).

## Prerequisites

Install **SANE backends**:

```bash
brew install sane-backends
```

This installs `scanimage`, `sane-find-scanner`, and the required backends including
`canon_dr` which supports the DR-P215 / P-215II scanner.

### Verify the scanner is detected

```bash
scanimage -L
```

Expected output:
```
device `canon_dr:libusb:002:003' is a CANON DR-P215 scanner
```

If no scanner is shown:
1. Check the scanner is plugged in via USB and powered on
2. Run `sane-find-scanner` to verify USB detection
3. Try a different USB port (the URI `:002:003` changes per port)

## Build & Run

### Via Xcode (recommended)

```bash
open OldScanner.xcodeproj
```

Then press **⌘R** to build and run.

## Usage

### Scanning

1. Launch the app — it auto-detects connected scanners
2. Select your scanner from the dropdown in the left sidebar
3. Configure scan settings:
   - **Mode**: Lineart / Grayscale / Color
   - **Resolution**: 100–600 dpi
   - **Duplex**: Scan both sides, with auto blank back page removal
   - **Brightness / Contrast**: Auto or manual fine-tune
4. Load paper into the document feeder
5. Click **Scan** or press the physical **Start button** on the scanner

The scanner will automatically feed and scan all pages until the feeder is empty.
Multiple scan sessions append to the current page list.

### Physical Button Mode

Toggle **Listen for scanner button** in the sidebar (on by default). When active,
pressing the big green Start button on the scanner triggers a scan automatically.
A pulsing icon indicates it's listening. Polling runs every ~1 second.

### Output

The **Output** section at the bottom of the sidebar controls how scanned pages are saved:

| Control | Behavior |
|---|---|
| **Format** | PDF / PNG / JPEG |
| **Quality** (JPEG only) | 5–100%, defaults to 30% |
| **Prefix** | Custom filename prefix (default `Scan`) |
| **Folder** | Choose output directory (default `~/Pictures/Scans`) |
| **Filename preview** | Shows actual filename(s) before saving |
| **Save** | Writes files — PDF as a single file, PNG/JPEG with `_page_N` suffix for multi-page |

Files are named `{prefix}_{timestamp}.pdf` (or `_page_1.png` etc. for images).
A toast notification confirms the save, and pages are cleared automatically.

### Page Management

- **Reorder**: Drag thumbnails to rearrange pages
- **Delete**: Hover over a thumbnail and click the red X
- **Preview**: Click any thumbnail to see a larger preview

## Project Structure

```
OldScanner/
├── OldScanner.xcodeproj            Xcode project
├── Package.swift                    SPM package (alternative build)
└── Sources/OldScanner/
    ├── OldScannerApp.swift          @main App entry
    ├── Assets.xcassets/             App icon
    ├── Models/                      Data types
    │   ├── ScannerDevice.swift
    │   ├── ScanMode.swift
    │   ├── ScanSettings.swift
    │   ├── ScannedPage.swift
    │   └── OutputSettings.swift
    ├── Services/
    │   └── ScanService.swift        Wraps scanimage via Process (actor)
    ├── ViewModels/
    │   └── ScannerViewModel.swift   @Observable state management
    └── Views/
        ├── ContentView.swift        Main split view (sidebar + detail)
        └── PageThumbnailView.swift  Page preview + drag source
```

The app shells out to `scanimage` (from SANE) for all scanner communication.
No kernel extensions or system modifications needed.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| "No scanners found" | Scanner not connected or power-cycled | Unplug/replug USB, wait 5s, click Refresh |
| "scanimage not found" | SANE not installed | `brew install sane-backends` |
| Scanner appears but won't scan | macOS ICA driver claims the device | Launch app again — SANE uses libusb which works alongside ICA |
| Physical button not working | Scanner disconnected or polling failed | Ensure scanner is connected and toggle Listen on/off |
| Drag-and-drop not reordering | Gesture tracking conflict | Try dragging more slowly between thumbnails |

## License

MIT
