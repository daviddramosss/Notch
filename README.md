<div align="center">
  <img src="Notch/Assets.xcassets/AppIcon.appiconset/Icon.png" alt="NotchPanel App Icon" width="128" height="128" />

  <h1>NotchPanel</h1>

  <p><strong>An iPhone-style Dynamic Island for macOS — built natively with Swift, SwiftUI, and AppKit.</strong></p>

  <p>
    <img src="https://img.shields.io/badge/macOS-13%2B-000000?style=flat&logo=apple&logoColor=white" alt="macOS 13+" />
    <img src="https://img.shields.io/badge/Swift-5%2B-F05138?style=flat&logo=swift&logoColor=white" alt="Swift 5+" />
    <img src="https://img.shields.io/badge/UI-SwiftUI%20%2B%20AppKit-0A84FF?style=flat" alt="SwiftUI + AppKit" />
    <img src="https://img.shields.io/badge/Dependencies-0-34C759?style=flat" alt="Zero Dependencies" />
    <a href="https://github.com/daviddramosss/Notch/releases"><img src="https://img.shields.io/github/v/release/daviddramosss/Notch?style=flat&color=5856D6" alt="Latest Release" /></a>
    <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-blue?style=flat" alt="MIT License" /></a>
  </p>
</div>

---

NotchPanel transforms the MacBook hardware notch into a persistent, interactive workspace that follows you across every desktop (*Space*) and full-screen app—giving you instant access to customizable widgets, pinned apps, live system & AirPods telemetry, and an AirDrop file shelf without breaking your workflow.

<!-- TODO: Replace with a short screen recording (GIF or GitHub-hosted MP4) showing hover expansion, Nook widgets, AirPods battery dropdown, Pinned Apps, and Tray/AirDrop -->
<div align="center">
  <img src="assets/demo.gif" alt="NotchPanel Demo" width="760" />
</div>

---

## Key Features

Built around a modular **Plug & Play widget architecture**, NotchPanel splits your notch into two fast-switching tabs—**Nook** and **Tray**—plus an always-ready header bar:

### Dynamic Island Experience
- **Seamless Hardware Integration:** Calculates the exact physical notch geometry using `NSScreen` auxiliary areas, with an automatic top-center fallback for external monitors and non-notch Macs.
- **Persistent Across macOS:** Floats at `.statusBar` window level as a non-activating `NSPanel`, remaining accessible across all Spaces and full-screen apps without stealing focus from your active window.
- **Customizable Appearance:** Switch between solid black and translucent dark material backgrounds, adjust panel height and corner radius, and reorder or toggle widgets from native Settings.

### Nook — Customizable Widgets
- **Now Playing Media Controls:** Live playback controls, track metadata, progress, and album artwork for **Spotify** and **Apple Music** using `MediaRemote` (C-API), `DistributedNotificationCenter`, and `NSAppleScript`.
- **Native Calendar:** Real-time weekly/daily schedule powered by `EventKit` that adapts responsively to the widget's allocated width.
- **Live Camera Mirror:** Instant, mirrored webcam preview embedding an `AVCaptureVideoPreviewLayer` directly inside SwiftUI—ideal for quick checks before joining a call.

### Header Bar — Quick Actions & Telemetry
- **Pinned Apps:** Pin up to two favorite apps to the left wing of the notch with live running indicators (`NSWorkspace`), one-click launch/focus, and process controls (quit, force quit, hide, relaunch, reveal in Finder).
- **System & AirPods Monitor:** Real-time CPU and RAM telemetry read directly from the Mach/Darwin kernel, paired with passive Bluetooth detection and an interactive **AirPods battery dropdown** (left, right, and case charge levels via `IOKit`).

### Tray — DropZone & AirDrop Shelf
- **Temporary File Shelf:** Drag files into the notch to hold them across Spaces and drag them back out whenever you need them.
- **Instant AirDrop:** Drop any file directly onto the AirDrop target to trigger macOS `NSSharingService` immediately.

---

## Engineering Highlights

NotchPanel is built with **zero third-party dependencies**—relying exclusively on native Apple frameworks and low-level macOS APIs:

- **Hybrid AppKit + SwiftUI Window Physics:** Uses a borderless, non-activating `NSPanel` with custom spring Bézier timing and continuous corner curves (`cornerCurve = .continuous`), paired with global/local `NSEvent` pointer monitors and popover-aware collapse protection ([`PanelWindowController.swift`](Notch/Core/PanelWindowController.swift), [`HoverDetector.swift`](Notch/Core/HoverDetector.swift)).
- **Dynamic C-API Bridging (`MediaRemote`):** Loads private `MediaRemote.framework` symbols at runtime via `dlopen`/`dlsym` and `@convention(c)` function pointers ([`MRMediaRemoteBridge.swift`](Notch/Modules/NowPlaying/MRMediaRemoteBridge.swift)).
- **Mach/Darwin Kernel Metrics:** Samples per-core CPU load and VM memory statistics directly through `host_processor_info`, `host_statistics64`, and `sysctlbyname`, with explicit `vm_deallocate` cleanup on a background utility queue ([`SystemMonitorManager.swift`](Notch/Modules/SystemMonitor/SystemMonitorManager.swift)).
- **IOKit HID Battery Inspection:** Queries `AppleDeviceManagementHIDEventService` entries in the I/O Registry to read individual AirPods left, right, and case battery percentages ([`AirPodsBatteryReader.swift`](Notch/Modules/SystemMonitor/AirPodsBatteryReader.swift)).
- **Sequential TCC Permission Orchestration:** Requests Calendar, Camera, and Automation permissions sequentially on first launch—using `AEDeterminePermissionToAutomateTarget` pre-checks to avoid overlapping or repetitive system popups ([`PermissionsManager.swift`](Notch/Permissions/PermissionsManager.swift)).

---

## Tech Stack & Architecture

| Layer | Technologies |
| :--- | :--- |
| **Language** | Swift 5+ |
| **UI & Animations** | SwiftUI, CoreAnimation (`NSAnimationContext`) |
| **Windowing & Events** | AppKit (`NSPanel`, `NSScreen`, `NSEvent`, `NSWorkspace`, `NSSharingService`) |
| **System & Low-Level APIs** | `AVFoundation`, `EventKit`, `IOBluetooth`, `IOKit`, `Darwin`/`Mach`, `MediaRemote` (`dlopen`/`dlsym`), `NSAppleScript` |
| **Architecture** | MVVM + Modular Widget Registry (`WidgetProtocol`, `WidgetRegistry`) |
| **Dependencies** | None (100% native Apple frameworks) |

**[Read the Full Architecture Documentation →](Notch/Docs/Architecture.md)**

---

## Installation (macOS 13+)

### Option 1: Download Prebuilt App
1. Go to the **[Releases](https://github.com/daviddramosss/Notch/releases)** page and download the latest **`NotchPanel.dmg`**.
2. Open the `.dmg` installer and drag **NotchPanel** into your **Applications** folder.
3. **First launch:** Because this is an open-source project distributed outside the paid Apple Developer notarization program, macOS Gatekeeper will ask for confirmation the first time you open it:
   - **macOS 13–14:** Right-click **NotchPanel** in Applications → **Open** → confirm.
   - **macOS 15+:** Try opening the app, then go to **System Settings → Privacy & Security** and click **Open Anyway**.
4. Hover over the MacBook camera notch to expand the panel and click the top-right **gear icon** to customize your widgets.

### Option 2: Build from Source
**Requirements:** macOS 13.0+ and Xcode 15+.

```bash
git clone https://github.com/daviddramosss/Notch.git
cd Notch
open Notch.xcodeproj
```

Select the **Notch** scheme targeting **My Mac** and press `⌘R` to build and run.

---

## Permissions & Privacy

NotchPanel runs **100% locally on your Mac** with zero analytics, telemetry, or external servers. System permissions are requested once on first launch and are only used for their corresponding features:

| Permission | Purpose |
| :--- | :--- |
| **Calendar** | Displays upcoming events in the Calendar widget (`EventKit`). |
| **Camera** | Powers the live Mirror widget (`AVFoundation`); video is never recorded or saved. |
| **Bluetooth** | Detects connected AirPods for the header battery indicator (`IOBluetooth` / `IOKit`). |
| **Automation (Apple Events)** | Reads playback metadata and sends media commands to Spotify and Apple Music. |

---

## Roadmap

- [ ] **Idle Resource Optimization:** Dynamically pause media and system monitor polling timers while the panel is collapsed.
- [ ] **Hot-Plug Multi-Monitor Support:** Automatically recalculate panel geometry when changing display resolutions or connecting external monitors.
- [ ] **Clipboard Manager:** Lightweight history panel to browse and reuse recent clipboard items directly from the notch.
- [ ] **Signed & Notarized Releases:** Automated release pipeline with code signing and notarization.

---

## License

Distributed under the **MIT License**. See [`LICENSE`](LICENSE) for more information.

---

*Built by [David Ramos De Lucas](https://github.com/daviddramosss).*
