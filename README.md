# Замеры.про — iOS

Native offline-first iPhone app for photo measurements.

## Project
- SwiftUI, iOS 17+
- Local project/photo/measurement storage
- Camera and photo-library import
- Photo calibration and measurement overlays
- Local PDF export and iOS share sheet

## Build
Open `ZameryPro.xcodeproj` in Xcode on macOS, select an iPhone destination, then build.

GitHub Actions runs an unsigned simulator/device archive validation on every push. An unsigned IPA is **not installable** on a physical iPhone; installing through iMazing requires a valid Apple development signature and provisioning profile.
