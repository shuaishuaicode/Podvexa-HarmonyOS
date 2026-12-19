# Third-party notices

Podvexa's ported protocol code and UI adaptation are distributed under GPL-3.0-or-later. See LICENSE for the full GPL version 3 text. Original copyrights remain with their respective authors.

- **CAPod**, darken and contributors, https://github.com/d4rken-org/capod — GPL-3.0. Local source revision: `5924b1de`. Public Continuity decoding, model identifiers, charging / wearing / lid state semantics, and golden test vectors derive from `ApplePods`, `DualApplePods`, `SingleApplePods`, `ProximityPairing`, and the corresponding device tests. The four `device_airpods_pro2_*.png` assets are copied from CAPod's `app/src/main/res/drawable-xxxhdpi`.
- **LibrePods**, Copyright (C) 2025 LibrePods contributors, https://github.com/kavishdevar/librepods — GPL-3.0-or-later. Local source revision: `5bc5079`. AACP handshake, subscription, feature flags, control packet layout, battery report layout and ear detection semantics derive from `AACPManager.kt`, `Packets.kt` and the protocol documentation. UI structure references the Android settings screen. The same `AACPManager.kt` included in the user's CAPod tree is byte-identical to this LibrePods source, so only one implementation was used as reference.

The protocol fixtures include upstream synthetic Pro 3 fixtures as well as captured messages; passing these tests is not hardware validation. History-dependent battery fallback expectations and incomplete frames were excluded from the public-parser golden set.

Modified/new ArkTS files constitute a HarmonyOS adaptation with runtime permission handling, bounded scanning, a native L2CAP transport, timeouts, acknowledged settings, stale-data handling and native ArkUI views. Android reflection, root modules and Xposed components are not included.

Account integration additionally adapts CAPod `AuthApiClient`, `AuthResponseCodec`, `AuthRepository`, `AuthSessionStore` and `PrivacyConsent` behavior. Android networking/Keystore/SharedPreferences code is replaced with HarmonyOS HTTP, CryptoArchitectureKit, AssetStoreKit and Preferences APIs. Remote policy URLs and public application identifiers reuse the user-configured CAPod values.

Popup port additionally adapts CAPod `PopupSkinCatalog`, `PopupGeometry`, `PopupHeroArtwork`, `PopUpContent` and `PopUpReaction`. All 11 skin definitions are retained; original `drawable-nodpi/popup_*.png` backgrounds/artwork and the applicable `drawable-xxxhdpi/device_*.png` assets are copied. Compose Canvas decoration geometry is adapted to SVG, with native ArkUI cards and battery indicators. `scripts/port-capod-popup-skins.py` reproduces the resource/catalog migration from the local reference tree without modifying it.
