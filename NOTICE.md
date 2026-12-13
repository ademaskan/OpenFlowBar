# Legal Notice & Interoperability Statement

## Non-Affiliation & Trademarks

**OpenFlowBar** is an independent, unofficial open-source project. It is **not** affiliated with, endorsed by, sponsored by, or connected to **1MORE Inc.** or any of its subsidiaries.

"1MORE", "SonoFlow", and other product names mentioned in documentation are trademarks or registered trademarks of their respective owners. They are referenced strictly for nominative identification of compatible Bluetooth hardware.

## Clean-Room Implementation

- All source code and vector artwork in this repository were written from scratch in Swift under the MIT License.
- No vendor source code, binaries, firmware images, logos, icons, or proprietary assets are included in this repository.
- OpenFlowBar communicates locally over standard macOS Bluetooth Serial Port Profile (SPP / RFCOMM UUID `00001101-0000-1000-8000-00805F9B34FB`) solely to achieve hardware interoperability with the user's own paired headphones.
- OpenFlowBar **never** contacts external vendor servers, collects telemetry, or interacts with firmware update (OTA) channels.

## Community References

Publicly documented Bluetooth SPP framing concepts from the open-source headphone interoperability community (including [Omega-Destroyer/PairFree](https://github.com/Omega-Destroyer/PairFree) and [FOnana/aero-q32-console](https://github.com/FOnana/aero-q32-console)) informed protocol understanding. No source code from those projects was copied into OpenFlowBar.
