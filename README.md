# Shine Twice

An iPhone and iPad app that turns any photo into a 3D spatial photo, with a comic background option and Instagram Reel and Post export.

## What it does

| Feature | How it works |
|---|---|
| Upload a photo | Photos picker. Nothing is uploaded to a server: all processing runs on the device. |
| Finds the main subject automatically | Apple Vision's "lift subject" model (`VNGenerateForegroundInstanceMaskRequest`), at the photo's full resolution (up to 4096 px). |
| Moving pink glow while it works | Drifting pink shadows over the photo, a rotating pink light around the edge, then a pulsing pink glow in the exact shape of the detected subject. |
| No blank areas, even zoomed in on iPad | The area behind the subject is filled in (multi-scale inpainting), so moving the subject never uncovers an empty hole. The 3D view also has a slight overscan, so the edges never show. When you pinch-zoom, the app switches to the full-resolution layers. |
| Strong 3D depth on the background | Per-pixel depth from Apple's Depth Anything V2 Core ML model. A Metal Core Image kernel shifts each background pixel by its depth, so near things move against far things, and the subject floats on top. It responds to the gyroscope (tilt the phone) or a finger drag. |
| Comic background styles | Tap **Comic** to pick a style: **Pop Art**, **Vintage Halftone**, **Clear Line**, **Vintage Comic** or **Ink**, modeled on your reference images. Only the background changes, and the subject stays photographic. Each style pulls colors toward its own palette, flattens detail into shapes, then adds ink outlines and halftone dots or cross-hatching, plus paper grain and, for the vintage styles, print aging. A style is built once, so switching back to it is instant. |
| Instagram export | Reel: 1080×1920 (9:16), 8 s. Post: 1080×1350 (4:5), 6 s. Both are H.264 MP4 at 30 fps, as seamless loops framed around the subject. You can save them to Photos or open the share sheet to post them to Instagram. |

## Requirements

- A Mac with **Xcode 16 or later**
- iPhone or iPad on **iOS 17 or later**. Use a real device: the subject detection and the gyroscope don't work in the Simulator.

## Set up (about 10 minutes)

1. **Get the depth model.** This is what gives the strong 3D depth.
   - Download **Depth Anything V2 (small, F16)** from Apple's Core ML models page: <https://developer.apple.com/machine-learning/models/>, or from Hugging Face: <https://huggingface.co/apple/coreml-depth-anything-v2-small>. The file is `DepthAnythingV2SmallF16.mlpackage`.
   - Drag it into the `ShineTwice/` folder, next to `App/` and `Views/`. Xcode picks it up automatically.
   - Without the model the app still works, but it uses a simple ground-plane depth (bottom near, top far), so the 3D effect is much weaker.
2. Open `ShineTwice.xcodeproj` in Xcode.
3. Select the **ShineTwice** target, open **Signing & Capabilities** and choose your **Team** (a free Apple ID works for your own devices). If Xcode complains that the bundle ID is taken, change `com.shinetwice.app` to something unique.
4. Plug in your iPhone or iPad, select it at the top of Xcode and press **Run** (⌘R).

## Customizing

- **Comic styles:** each style is a `ComicRecipe` in `Processing/ComicStylizer.swift`, with its palette, outline weight, dot size, paper color, grain and aging. Edit the numbers there, or add a new case to `ComicStyle` to create a new style.
- **Depth strength:** `maxOffset` in `Processing/SpatialScene.swift` (3% of the photo by default) and `focus` in `Processing/SpatialRenderer.swift`.
- **Video lengths and sizes:** `ExportFormat` in `Export/VideoExporter.swift`.
- **Colors, fonts and logo:** `App/Theme.swift`.

## Project layout

```
ShineTwice/
  App/          app entry, state, theme and logo
  Views/        home, processing (pink glow), editor, export sheet, Metal preview
  Processing/   subject mask, depth, background fill, comic filter, 3D renderer + Metal kernel
  Export/       Instagram video writer
```

## Notes

- Apple's own "Spatial Scene" generator in Photos isn't available to third-party iOS apps (an Apple engineer confirmed this on the Apple developer forums), so Shine Twice builds its own version from the subject mask and depth.
- The project uses build settings `MTL_COMPILER_FLAGS = -fcikernel` and `MTLLINKER_FLAGS = -cikernel` so the `.metal` file compiles as a Core Image kernel. If you add regular Metal shaders later, put them in a separate target or library.

### About the comic styles

The styles are built from Core Image filters on the phone, so they're free, private and take about a second. They copy each reference's colors, outlines, dots and paper, but they can't redraw a scene the way the reference images do (for example, turning a messy street into clean, simplified line art). Matching the references exactly would need an image-generation AI service, which could be added later as an optional "AI redraw" step.
