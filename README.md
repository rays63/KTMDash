# KTMDash

Personal iOS app that searches with Google Places, navigates with the Google
Navigation SDK, and pushes turn-by-turn instructions over Bluetooth LE to the
Gen-3 TFT dash of a KTM Duke 200 (2026) — so the phone can stay in a pocket and
the bike does the guiding.

Built for one rider, one phone, one bike, in Kathmandu, which drives on the
left. Not a product.

---

## What is actually proven

This project separates what has been seen working from what has merely been
written, because on the dash side the difference is most of the risk. Nothing
below is marked done on the strength of the code compiling.

| | State |
|---|---|
| Routing in Nepal | **Works.** Real routes from the Kathmandu valley, no errors against the Navigation SDK. |
| Places autocomplete in Nepal | **Works.** Returns real Kathmandu places. |
| Dash handshake and authentication | **Works on the bike.** Verified 13 Dec 2026: silent reconnect from the stored key pool, link stable, the dash greeted the rider by name. |
| Writing text to a dash slot | **Works on the bike.** Confirmed by eye on the dash. |
| Turns reaching the dash during a live ride | **Not yet verified.** The bridge is written and unit-tested; it has never run a real route end to end on the bike. |
| Devanagari road names on the dash | **Not yet verified.** The dash font has no Devanagari glyphs, so names are romanised (`लाजिम्पाट सडक` → `Lajimpat Sadak`) before being sent. Tested in isolation, not on the dash. |
| Which dash slot shows which field | **Unknown.** Writes are accepted; where each value physically lands on the 5" display has not been mapped. |
| Guidance with the screen locked | **Not yet verified.** Google document background location and notifications but never state that the `didUpdateNavInfo` feed keeps its cadence when locked. The ride log exists to answer this. |
| Bike telemetry (RPM, fuel, odometer…) | **Not solved by anyone.** See Known limitations. |

---

## What it does

- **Search** — Places Autocomplete, recent destinations, **Home and Work** in
  one tap, or paste a Google Maps link or a `lat,lng` pair.
- **Navigate** — Google routing with live re-routing, or an OpenStreetMap stack
  that needs no API key at all. Switchable in Settings.
- **Dash** — maps each Google manoeuvre to the dash's own icon table (all 66 of
  them, with left-hand-traffic roundabout exits), formats distance, ETA and road
  name to fit the dash's byte budget, and writes them over BLE.
- **Free-tier counter** — Settings shows how much of Google's monthly free
  allowance this app has spent. It counts locally rather than fetching: Google
  publish no remaining-quota API for a client holding an API key.
- **Ride log** — every route, feed update and dash write as JSONL, exportable
  from the phone. This is how the unverified rows above get settled.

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

Enable these APIs on a project with **billing enabled** — billing must be on
even while you stay inside the free allowances:

- Navigation SDK for iOS (`navigationsdk.googleapis.com`)
- Maps SDK for iOS
- Places API (New)

Create an API key and restrict it:
- **Application restriction:** iOS apps → bundle ID `ray.Ktmdash.np`
- **API restriction:** the three APIs above only

The bundle ID is case-sensitive, and the console accepts a wrong case without
complaint — a key restricted to `ray.ktmdash.np` rejects `ray.Ktmdash.np` with
`PERMISSION_DENIED`, which costs an hour to diagnose. Restriction changes also
take a minute or two to propagate.

**Free allowances, per billing account, per month** (verified December 2026
against [Google's pricing list](https://developers.google.com/maps/billing-and-pricing/pricing)):

| SKU | Free | Then |
|---|---|---|
| Navigation Request (Enterprise) | 1,000 | $25 / 1,000 |
| Autocomplete, per request (Essentials) | 10,000 | $2.83 / 1,000 |
| Mobile Native Dynamic Maps | Unlimited | — |

Starting guidance, re-routing and traffic updates cost nothing beyond the route
request. The map is free only *without* a map ID; adding one moves it to the
Dynamic Maps SKU and a 10,000 cap.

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
  App/            entry point, SDK bootstrap, settings, theme, shape language,
                  free-tier counter, environment
  Permissions/    location, notifications, Google terms gate
  Search/         Places autocomplete, link parser, recents, Home and Work
  Navigation/     session wrapper, turn model, ride screen, turn card
  Mapping/        manoeuvre -> dash icon, dash text formatting, the BLE bridge
  OSM/            Nominatim, OSRM, on-phone guidance engine, tile map
  Dash/           vendored KTMNav BLE stack + read-only bike diagnostics
  Diagnostics/    JSONL ride log and viewer
KTMDashTests/     unit tests
```

Three tabs: **Navigate** (destination, turn card, map), **Bike** (the machine
and read-only diagnostics), **Settings**. Search is a sheet over Navigate, not
a tab, so choosing a destination and riding there is one action. The ride log
lives under Settings — it is for diagnosing a problem, not for mid-ride.

The look is dark, angular and orange: corners cut at 45°, uppercase tracked
labels, and orange used only to mean *this is live*. Large touch targets, and
nothing that needs a careful tap.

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

## Navigation providers

KTMDash can run either stack; switch in **Settings → Navigation provider**.
They are kept strictly separate, because Google's terms require Google content
to be shown only with Google maps.

| | Google | OpenStreetMap |
|---|---|---|
| Search | Places Autocomplete (New), type-ahead | Nominatim, **submit only** |
| Routing | Navigation SDK | OSRM demo server |
| Guidance & re-routing | Google, in the SDK | Computed on the phone |
| Map | GMSMapView | MapKit + OSM raster tiles |
| API key | Required, billed | None |

**Why OSM search has no type-ahead.** The Nominatim usage policy lists, under
uses that are "strictly forbidden and will get you banned": *"Auto-complete
search — This is not yet supported by Nominatim and you must not implement such
a service on the client side using the API."* So OSM search runs on submit.
The client also holds to the policy's one-request-per-second limit, sets a
distinct User-Agent, and caches repeated queries.
https://operations.osmfoundation.org/policies/nominatim/

**Why guidance is ours in OSM mode.** OSRM is stateless: it returns one static
route and offers no session, guidance or re-routing. `OSMGuidanceEngine` does
the live work — snapping to the route, advancing steps, detecting that the
rider has left the route, and re-requesting. It emits the same `TurnUpdate` the
Google path does, so the debug panel, ride log and the Phase 2 dash bridge are
provider-agnostic.

**Tiles.** Only the current viewport is fetched; there is no prefetch and no
offline mode, both of which the OSM tile policy forbids. "© OpenStreetMap
contributors" is shown on the map and never hidden.
https://operations.osmfoundation.org/policies/tiles/

## Known limitations

- **Background feed behaviour is unverified.** Google document background
  *location updates* and background *notifications*, but never state that the
  `didUpdateNavInfo` feed keeps its cadence with the screen locked. The ride
  log is designed to answer this empirically. This is the one that matters: the
  whole point is a phone in a pocket.
- **OSRM has no motorcycle profile.** The demo server offers car, foot and
  bike; KTMDash uses the car profile, same as the Google side uses driving.
- **The OSRM demo server offers no uptime guarantee** and asks for
  "reasonable, non-commercial use". Fine for one rider, but it can be slow or
  unavailable.
- **Two-wheeler routing mode is not used** — it does not cover Nepal. KTMDash
  uses `GMSNavigationTravelMode.driving`.
- **Places session tokens will not close.** The design passes a Place ID straight
  to a navigation waypoint and never calls Place Details, so autocomplete is
  billed per request (10,000 free a month) rather than under the session SKU,
  which is unlimited and free. A deliberate trade: closing the session would
  mean a Place Details call we do not otherwise need.
- **The free-tier counter is ours, not Google's.** Google publish no API that
  tells a client holding an API key how much free quota is left — usage lives
  in the Cloud console behind OAuth. So the counter tallies the calls this app
  makes: exact for this app, blind to anything else on the same key or billing
  account. The console is the source of truth.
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
- **Nor any other app that speaks this protocol.** Two apps registered for BLE
  state restoration both receive the dash's handshake nonce over one
  multiplexed link and both answer it, and the dash takes whichever reply lands
  first. That failure looks exactly like broken crypto and cost days to find.
  If the handshake will not complete, check what else is installed.

## Tests

95 unit tests, run with the `xcodebuild test` command above. They cover the
parts where being wrong is expensive and a human would not notice: the
manoeuvre-to-dash-icon table (all 66, including that left- and right-hand
traffic never share a roundabout icon), distance and ETA strings that must fit
a fixed byte budget, Devanagari romanisation, Google Maps link parsing, the
free-tier counter's month rollover, and that the redacted key status can never
contain the key.

They do not, and cannot, test the dash. That is what the bike is for.

## Credits

The dash protocol comes from [KTMNav](https://github.com/vxnu20/KTMNav) (MIT),
itself ported from [KTM-Nav-GEN3](https://github.com/Pavanayi1/KTM-Nav-GEN3)
(MIT). Both carry their licence notices in the vendored files. KTMDash does not
reuse KTMNav's MapKit routing.

Full attributions, including the artwork and the KTM wordmark used as an icon,
are in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

**KTMDash is not affiliated with, endorsed by, or connected to KTM AG.** "KTM"
is their trademark. This is one rider's personal project.
