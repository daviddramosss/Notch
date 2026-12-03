# Architecture & Roadmap: NotchPanel (macOS)

## 1. Architectural Rationale

NotchPanel is designed as a native macOS utility that brings and expands the "Dynamic Island" interaction model to MacBooks with a hardware notch (and gracefully adapts to external or non-notch displays).

To achieve smooth OS-level integration without sacrificing performance or introducing visual artifacts, the app uses a **hybrid architecture (AppKit + SwiftUI)** structured around **MVVM (Model–View–ViewModel)** and a decoupled modular registry:

* **AppKit (`NSPanel`, `PanelWindowController`, `HoverDetector`):** Handles low-level windowing and system event infrastructure.
  * Configures a borderless (`.borderless`), non-activating (`.nonactivatingPanel`), full-size content window floating at the `.statusBar` level.
  * Computes the exact physical notch geometry via `NSScreen` hardware APIs (`auxiliaryTopLeftArea`, `auxiliaryTopRightArea`), with a centered fallback for displays without a notch.
  * Tracks global and local pointer events via `NSEvent` to orchestrate panel expansion, collapse, and popover/menu collapse protection.
  * Enforces single-instance lifecycle management via `NSRunningApplication`.
* **SwiftUI:** Acts as the declarative rendering engine for the UI—drawing the panel shell, navigation tabs (**Nook** and **Tray**), elastic containers, settings window, and widgets.
* **Modular Layer (`WidgetRegistry` + Managers):** Each feature operates in isolation through a dedicated `Manager` (business logic and system API integration), observable state, and presentation views.

---

## 2. Development Status

### Completed Phases

* **Phase 1: Core Windowing, Geometry & Hover Detection**
  * Suppressed standard app windows and configured a floating, frameless `NSPanel`.
  * Implemented physical notch geometry detection with automatic fallback for external monitors and non-notch Macs.
  * Built global and local hover/click detection using `NSEvent.addGlobalMonitorForEvents` and `addLocalMonitorForEvents`.
  * Added smooth expand/collapse animations with continuous corner interpolation (`cornerCurve = .continuous`).

* **Phase 2: Modular Architecture & Preferences**
  * Built `WidgetRegistry` for dynamic widget registration, ordering, and lifecycle control (`activate`/`deactivate`).
  * Implemented a native preferences window (`SettingsView`) backed by `UserDefaults` via `@AppStorage`.
  * Added customization for expanded height, corner radius, background style, activation behavior, and widget ordering.

* **Phase 3: Media Controls & Calendar**
  * Built `NowPlayingManager` using `MRMediaRemoteBridge` (dynamic C-API loading of `MediaRemote.framework` via `dlopen`/`dlsym`) alongside `DistributedNotificationCenter` and `NSAppleScript` for Spotify and Apple Music.
  * Added album artwork downloading and caching with generation tracking to prevent race conditions.
  * Integrated `EventKit` in `CalendarWidgetManager` with a responsive weekly/daily layout that adapts to available width.

* **Phase 4: Camera Mirror, DropZone & System Monitor**
  * Built real-time video preview with `AVCaptureSession` and a mirrored `AVCaptureVideoPreviewLayer` inside `CameraView`.
  * Created the **Tray** file dropzone (`DropzoneView`) supporting temporary drag-and-drop storage and instant AirDrop sharing via `NSSharingService`.
  * Implemented live CPU and RAM monitoring via Mach/Darwin kernel calls (`host_processor_info`, `host_statistics64`, `sysctlbyname`).
  * Added passive Bluetooth device monitoring (`IOBluetooth`) and AirPods left/right/case battery reading via `IOKit` (`AppleDeviceManagementHIDEventService`).

* **Phase 5: Pinned Apps & Stabilization**
  * Added configurable app shortcuts on the left wing of the panel header.
  * Enforced a maximum of 2 visible pinned apps to preserve visual symmetry and avoid colliding with the camera notch area.
  * Implemented real-time running-state detection (`NSWorkspace`) and process actions: quit (`terminate`), force quit (`forceTerminate`), hide, relaunch, and reveal in Finder.
  * Added quick action popovers and standard context menus.

* **Phase 6: Critical System Hardening**
  * Shielded `HoverDetector` while secondary windows, menus, or popovers are open to prevent unexpected panel collapses.
  * Added single-instance enforcement in `AppDelegate` to eliminate duplicate instances on login or Xcode launches.
  * Unified TCC permission handling in `PermissionsManager` to run sequentially once on first launch, preventing overlapping or repeated system prompts.

### Planned Phases

1. **Idle Resource Optimization & Dynamic Multi-Monitor Support**
   * Dynamically suspend polling timers (media playback and system monitor) while the panel is collapsed.
   * React smoothly to display resolution changes and hot-plugged external monitors.
2. **Clipboard Manager**
   * Add a lightweight clipboard history module accessible directly from the notch.
3. **Packaging & Distribution**
   * Configure code signing and notarization for standalone distribution.
   * Automate clean `.dmg` / `.app` release builds.

---

## 3. Project Structure

```text
Notch/
├── NotchPanelApp.swift                    Entry point (@main), delegates lifecycle to AppDelegate
├── NotchPanelView.swift                   Root SwiftUI view (header, Nook/Tray tabs, widget layout)
├── Info.plist                             System metadata & privacy usage descriptions
├── Assets.xcassets                        App icon and visual assets
│
├── Core/
│   ├── AppDelegate.swift                  App lifecycle, single-instance guard, and menu bar StatusItem
│   ├── PanelWindowController.swift        Notch geometry, window level, and NSPanel expand/collapse animation
│   ├── PanelViewModel.swift               Reactive panel state (isExpanded, isMenuOrPopoverOpen, dimensions)
│   └── HoverDetector.swift                Global/local pointer tracking and popover collapse protection
│
├── Docs/
│   └── Architecture.md                    Technical architecture documentation
│
├── Infrastructure/
│   ├── AppSettings.swift                  Persistent user preferences via @AppStorage / UserDefaults
│   └── WidgetRegistry.swift               Central widget registry, ordering, and lifecycle orchestration
│
├── Modules/
│   ├── WidgetProtocol.swift               Base widget contract (id, title, activate, deactivate)
│   ├── Calendar/
│   │   ├── CalendarWidgetManager.swift    EventKit integration and event fetching
│   │   └── CalendarView.swift             Responsive calendar and upcoming events UI
│   ├── Camera/
│   │   ├── CameraManager.swift            AVCaptureSession lifecycle management
│   │   └── CameraView.swift               NSViewRepresentable mirrored camera preview
│   ├── DropZone/
│   │   ├── DropzoneManager.swift          Drag-and-drop file shelf state and AirDrop sharing service
│   │   └── DropzoneView.swift             Tray drop targets for files and AirDrop
│   ├── NowPlaying/
│   │   ├── MRMediaRemoteBridge.swift      Dynamic C bridge to MediaRemote.framework (dlopen/dlsym)
│   │   ├── NowPlayingManager.swift        Playback state, metadata, and artwork caching
│   │   └── NowPlayingView.swift           Media playback controls, progress, and track details
│   ├── PinnedApps/
│   │   ├── PinnedApp.swift                Pinned application data model
│   │   ├── PinnedAppsManager.swift        App launching, running-state observers, and process control
│   │   └── PinnedAppsHeaderView.swift     Header shortcuts (max 2) and action popovers
│   └── SystemMonitor/
│       ├── SystemStats.swift              Hardware metrics data model
│       ├── SystemMonitorManager.swift     Mach/Darwin kernel calls for CPU and RAM telemetry
│       ├── BluetoothManager.swift         Passive Bluetooth connection monitoring (AirPods)
│       ├── AirPodsInfo.swift              AirPods battery state model
│       ├── AirPodsBatteryReader.swift     IOKit HID reader for left/right/case battery levels
│       ├── AirPodsBatteryDropdown.swift   Interactive battery breakdown popover
│       └── SystemHeaderView.swift         Header telemetry indicators
│
├── Permissions/
│   └── PermissionsManager.swift           Centralized, sequential TCC permission orchestration
│
└── Settings/
    └── SettingsView.swift                 Native modular preferences window
```
