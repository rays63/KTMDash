# KTMDash

Personal iOS app that searches with Google Places, navigates with the Google
Navigation SDK, and (Phase 2) pushes turn-by-turn instructions over Bluetooth LE
to the Gen-3 TFT dash of a KTM Duke 200 (2026).

Built for one rider, one phone, one bike, in Kathmandu. Never published.

> **Status: Phase 1, in progress.** The project scaffold builds and runs.
> Search, navigation and the debug feed are not implemented yet.
> This README is completed at the end of Phase 1.

---

## Requirements

| | |
|---|---|
| Xcode | 26.0 or later (Navigation SDK requirement) |
| iOS | 17.0 or later |
| Dependencies | Swift Package Manager only |

Verified locally on Xcode 26.3 / iOS Simulator SDK 26.2.

## Dependencies

Resolved automatically by SPM — nothing to install by hand.

| Package | Version |
|---|---|
| [ios-navigation-sdk](https://github.com/googlemaps/ios-navigation-sdk) → `GoogleNavigation` | 11.4.0 |
| [ios-places-sdk](https://github.com/googlemaps/ios-places-sdk) → `GooglePlaces` | 11.4.1 |
| [ios-maps-sdk](https://github.com/googlemaps/ios-maps-sdk) → `GoogleMaps` | 11.4.0 (transitive) |

`GoogleNavigation` declares `ios-maps-sdk` as a dependency, so the Maps SDK does
not need to be added separately. Places does.

## Setup

### 1. Google Cloud

Enable these APIs on a project with **billing enabled** (the Navigation Request
SKU has no free tier):

- Navigation SDK for iOS (`navigationsdk.googleapis.com`)
- Maps SDK for iOS
- Places API (New)

Create an API key and restrict it:
- **Application restriction:** iOS apps → bundle ID `np.com.maharjanraymond.ktmdash`
- **API restriction:** the three APIs above only

### 2. Local secrets

```sh
cp Config/Secrets.xcconfig.example Config/Secrets.xcconfig
```

Edit `Config/Secrets.xcconfig` and set `GOOGLE_MAPS_API_KEY`.

`Config/Secrets.xcconfig` is git-ignored and must never be committed. The key is
substituted into `Config/Info.plist` at build time and read at runtime through
`Secrets.swift`, which never logs the value — only a redacted status string.

### 3. Build

```sh
xcodebuild build -project KTMDash.xcodeproj -scheme KTMDash \
  -sdk iphonesimulator -destination 'generic/platform=iOS Simulator'

xcodebuild test -project KTMDash.xcodeproj -scheme KTMDash \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

## Layout

```
Config/           xcconfig build settings, Info.plist
KTMDash/
  App/            entry point, SDK bootstrap, settings, theme, environment
  Permissions/    location, notifications, Google terms gate
  Search/         Places autocomplete, link parser, recents
  Navigation/     session wrapper, turn model, ride screen, debug panel
  Dash/           vendored KTMNav BLE stack + read-only bike diagnostics
  Diagnostics/    JSONL ride log and viewer
KTMDashTests/     unit tests
```

Five tabs: **Ride** (debug-first, collapsible map), **Search**, **Bike**
(read-only diagnostics), **Log**, **Settings**.

`KTMDash/` and `KTMDashTests/` are Xcode *file-system synchronized groups*
(`objectVersion = 77`): new Swift files are picked up from disk automatically,
with no `project.pbxproj` edit needed.

## Permissions and background modes

| Key | Why |
|---|---|
| `NSLocationWhenInUseUsageDescription` | Required by the Navigation SDK setup docs |
| `NSLocationAlwaysAndWhenInUseUsageDescription` | Guidance must survive a locked screen |
| `NSMotionUsageDescription` | Pre-announced as required by a future Nav SDK major release |
| `UIBackgroundModes: location` | Apple: setting `allowsBackgroundLocationUpdates` without it is a fatal error |
| `UIBackgroundModes: audio` | Required by the Navigation SDK's Xcode setup |
| `UIBackgroundModes: bluetooth-central` | The dash link must survive a pocketed phone |
| `NSBluetoothAlwaysUsageDescription` | Connecting to the dash |

## Known limitations

- **Nepal coverage is unverified.** No Google doc states that the Navigation SDK
  is unavailable in any country, and none lists coverage. Unproven until a real
  route request succeeds in Kathmandu.
- **Background feed behaviour is unverified.** Google documents background
  *location updates* and background *notifications*, but never states that the
  `didUpdateNavInfo` feed keeps its cadence with the screen locked. The Phase 1
  ride log is designed to answer this empirically.
- **Two-wheeler routing mode is not used** — it does not cover Nepal. KTMDash
  uses `GMSNavigationTravelMode.driving`.
- **Places session tokens will not close.** The design passes a Place ID straight
  to a navigation waypoint and never calls Place Details, so autocomplete is
  billed per request rather than per session.
- **Bike telemetry is not available.** A 64-datapoint signal schema exists
  (RPM, gear, fuel level and range, odometer, coolant and oil temperature, lean
  angle, wheel speeds, TPMS) and its wire format over the dash's PRPC channel
  (service `0600`) is documented byte-exact. But nobody has got a dash to
  stream it — the KTM-Nav-GEN3 project reports "the service is present but the
  writes are rejected", and lists it as an open problem. KTMDash therefore
  reports **whether** your dash exposes PRPC, and does not attempt the writes.
  What it can read today: Device Information strings, VIN, handlebar buttons,
  and the full GATT table.
- **Whether a Duke 200 exposes PRPC at all is unknown** until the Bike tab is
  run against the real bike. Service presence varies by model year and firmware.
- **KTM Connect must not be connected to the bike at the same time** as KTMDash.

## Credits

See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). The Phase 2 dash protocol
comes from [KTMNav](https://github.com/vxnu20/KTMNav) (MIT), itself ported from
[KTM-Nav-GEN3](https://github.com/Pavanayi1/KTM-Nav-GEN3) (MIT).

Not affiliated with KTM.
