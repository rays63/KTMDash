# Third-party notices

KTMDash is a personal, unpublished app. It uses the third-party components below.

---

## Google Maps Platform SDKs for iOS

- **Navigation SDK for iOS** 11.4.0 — https://github.com/googlemaps/ios-navigation-sdk
- **Maps SDK for iOS** 11.4.0 — https://github.com/googlemaps/ios-maps-sdk (pulled in by the Navigation SDK)
- **Places SDK for iOS** 11.4.1 — https://github.com/googlemaps/ios-places-sdk

Used under the [Google Maps Platform Terms of Service](https://cloud.google.com/maps-platform/terms).
The SDK package manifests are Apache-2.0; the binary frameworks they vend are
governed by the Google Maps Platform terms, not Apache-2.0.

The Navigation SDK's terms require that open-source licence information is
reachable from inside the app. KTMDash exposes it in **Settings → Open-source
licences**, via `GMSNavigationServices.openSourceLicenseInfo()`.

---

## KTM dash BLE protocol (BCCU)

Present in this repository under `KTMDash/Dash/`. Every vendored file carries the
combined MIT notice below in its header, and KTMDash's own changes inside those
files are marked with `KTMDash:` comments.

Vendored files: `BccuCrypto.swift`, `BccuProtocol.swift`, `BikeConnection.swift`,
`KeyStore.swift`.

The dash protocol and session crypto are reused from:

**KTMNav** — https://github.com/vxnu20/KTMNav
Files: `KTMNav/BLE/BikeConnection.swift`, `BccuCrypto.swift`, `BccuProtocol.swift`, `KeyStore.swift`.

KTMNav is MIT licensed, and its own `LICENSE` records that those files are in
turn ported from **Navigator Gen3 / KTM-Nav-GEN3**
(https://github.com/Pavanayi1/KTM-Nav-GEN3), also MIT.

Both notices must be preserved verbatim in any copied file:

```
MIT License

Copyright (c) 2026 KTM Nav iOS contributors

Portions of this software (the BCCU dash protocol and session crypto in
KTMNav/BLE/) are ported from Navigator Gen3 / KTM-Nav-GEN3
(https://github.com/Pavanayi1/KTM-Nav-GEN3):
Copyright (c) 2026 OpenDash contributors, MIT License.

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

KTM, Husqvarna and KTM Connect are trademarks of their respective owners.
KTMDash is not affiliated with, endorsed by, or supported by KTM.


---

## KTM telemetry signal schema

`KTMDash/Dash/` reports which services a dash exposes, including the PRPC
telemetry channel. The 64-datapoint signal schema referenced in that reporting
originates from the official KTM Connect app's `assets/CUKT_bCCU.json`
("Datapoint master schema ktm-telemetry service in bCCU"), documented in
[KTM-Nav-GEN3](https://github.com/Pavanayi1/KTM-Nav-GEN3) (MIT).

KTMDash does **not** bundle that schema file and does **not** write to the PRPC
channel. It only reports whether the service is present. Per the KTM-Nav-GEN3
README, telemetry streaming is unsolved: "the service is present but the writes
are rejected."

## Artwork

**200 Duke illustration** — `KTMDash/Assets.xcassets/Duke200.imageset/duke200.png`

A stylised illustration of the bike, supplied by the owner of this build and
used on the Bike card, with its background cut out for this app.

Used with the permission of its owner, who is also the owner of this build.

**"KTM" wordmark** — `KTMDash/Assets.xcassets/KTMMark.imageset/`
and the app icon, `KTMDash/Assets.xcassets/AppIcon.appiconset/appicon.png`

The Bike tab icon, the badge on the Bike card, and the home-screen icon. This
is our own rendering of the letters K-T-M in a condensed italic face, drawn for
this app — it is not KTM's logo file. The word KTM is nonetheless KTM AG's trademark, and using it
to mark an app is something only they can license.

The source for this repository is public, but the app itself is not
distributed: it is built and installed on one phone, by its owner, for his own
bike. It is not on the App Store, there is no binary release, and it is not
offered to anyone else.

That is the basis on which the mark is used here — identifying which motorcycle
this personal project talks to, not badging a product. No sponsorship,
endorsement or affiliation is claimed or implied, and none exists. If KTM AG
would prefer the mark not be used this way, it will be removed on request.

Anyone forking this with the intention of distributing it, or of putting it in
front of users other than themselves, should replace the mark first.

KTMDash is not affiliated with, endorsed by, or connected to KTM AG.
