# AG iPhone Camera

<p align="center">
  <strong>Native Swift · SwiftUI · AVFoundation · Metal · Core Image · Vision</strong><br/>
  Built specifically for <strong>iPhone 17 Pro Max</strong> (iOS 26.0+ · Runtime target: iOS 27.3)
</p>

AG iPhone Camera is an original, modular native iOS camera application combining the strongest photographic principles of **Halide Mark III, Moment Pro Camera II, ProCamera, Reeflex, Photon Camera, Obscura V, Leica LUX, B612, Facetune, Focos, VSCO, Spectre Camera, and Camera+**—plus an original Photographic Styles 3-inspired texture & skin engine—with **100% on-device processing** and honest hardware reporting.

> **Important:** Physical variable aperture (`ƒ/1.48–ƒ/4.0`) is exclusive to iPhone 18 Pro Max hardware, and Apple's internal Photographic Styles 3 ISP pipeline is not exposed via public iOS APIs. AG iPhone Camera maximizes legitimate software capability on iPhone 17 Pro Max through Bayer RAW development, multi-frame HDR fusion, Metal frequency-separated skin rendering, and real-time colour science.

## Key Capabilities
- **Three Processing Pipelines:** **AG Pure / Process Zero** (Bayer RAW-first), **AG Natural** *(default)*, and **AG Smart HDR Fusion** (multi-frame bracket alignment & ghost-weighted fusion).
- **Dynamic Range Enhancer:** User-locked `Off / Light / Medium / Strong` + continuous **0–100% Processing Intensity**.
- **AG Photographic Styles Engine:** *Standard*, *Soft Skin*, *Glow*, *Film*, *Fine Detail*, *Natural Texture*, independent grain, fade, halation, warmth, tint, tone, and colour controls.
- **On-Device Live Beauty Engine:** Vision face/landmark exclusion masks (protects eyes, eyebrows, eyelashes, lips, hair) + bilateral frequency separation that smooths uneven tone while preserving natural pores.
- **20 Original AG Looks & `.cube` LUT Studio:** Import, categorize, rename, delete, preview-only vs baked-in, and stack 3D LUTs alongside RGB Curves, 8-band HSL, 3-way Colour Wheels, and Split Toning.
- **Pro Camera & Monitoring:** Manual ISO, shutter speed, EV, WB (with grey-card sampling), manual focus, Shutter/ISO Priority, independent AF/AE reticles, live RGB/luminance histogram, zebra stripes, clipping warnings, Sobel focus peaking, magnified loupe, CoreMotion horizon level, and physical lens locking (`13mm`, `24mm`, `100mm`, `2x`/`8x` crop, `18MP` front).
- **Computational Studio:** Long Exposure (*Water Smoothing, Cloud Motion, Light Trails, Moving Object Blur, Crowd Removal, Night Traffic Trails*), Portrait Depth & Computational Bokeh (post-capture refocus + virtual lighting), Panorama Stitching, and Focus Stacking.
- **Professional Video:** Runtime-gated 1080p/4K/maxFPS, H.264/HEVC/ProRes/Apple Log/Apple Log 2, HDR, external storage URL, manual controls, audio sync.
- **Library & Non-Destructive Editor:** PhotoKit integration, local original vault with JSON edit recipes, EXIF inspector, RAW/Live/Burst/Bracket grouping, ratings, favourites, search, crop, perspective correction, export.

## Repository Structure
- `RESEARCH/` — Verified competitive analysis (all 13 apps) & iPhone 17 Pro Max vs 18 Pro Max compatibility matrix.
- `Documentation/` — Architecture, honest feature inventory, image-quality validation plan, release notes.
- `AGiPhoneCamera/` — Complete native SwiftUI app organized into 18 independent engines.
- `Tests/` — Automated unit tests covering processing, HDR fusion, beauty/skin masks, colour/texture/grain, `.cube` LUTs, RAW helpers, long exposure, panorama, focus stacking, and capture config.
- `project.yml` — XcodeGen specification generating `AGiPhoneCamera.xcodeproj`.
- `.github/workflows/ios-build.yml` — Automated macOS CI/CD pipeline (`xcode-27`) running unit tests, packaging `AGiPhoneCamera.ipa`, validating bundle & SHA-256, and uploading artifacts/releases.

## Building Locally (macOS + Xcode 27)
```bash
brew install xcodegen
xcodegen generate
open AGiPhoneCamera.xcodeproj
```

## Signing Notice
Automated release builds produce an **unsigned** `AGiPhoneCamera.ipa` (no private signing certificates are committed). Sign via **SideStore**, **AltStore**, **Sideloadly**, or **Feather** before installing on your iPhone 17 Pro Max.

## License
MIT License — see [LICENSE](LICENSE).
