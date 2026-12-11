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

## KTM dash BLE protocol (BCCU) — Phase 2

> Not yet present in this repository. This section is recorded now because the
> attribution chain is a fixed decision, and will apply the moment the code lands
> under `KTMDash/Dash/`.

The dash protocol and session crypto will be reused from:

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
