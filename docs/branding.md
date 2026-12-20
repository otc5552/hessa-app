# Branding assets

Everything here comes from one source image: `/downloads/1000115318-73a756f1-dc595a6e.jpg`
(1254x1254, RGB, its rounded corners sitting on a black surround). Nothing is
stretched and nothing is re-drawn by hand.

## What is generated and where

| Asset | Path | How it is made |
| --- | --- | --- |
| In-app mark | `assets/brand/mark.png` (512) | The source with the black surround flood-filled to transparency, kept square |
| Screen wash | `assets/brand/background.jpg` (1080x1920) | The mark, blurred, desaturated, lifted and blended 88% towards white, cropped to cover |
| Launcher icon | `android/app/src/main/res/mipmap-{m,h,xh,xxh,xxxh}dpi/ic_launcher.png` | The mark full-bleed on a gradient sampled from its own edges |
| Adaptive icon | `mipmap-anydpi-v26/ic_launcher.xml` + `ic_launcher_background.png` + `ic_launcher_foreground.png` | Background is that same edge gradient; foreground is the mark at 80% of 108dp so the wordmark stays inside the 66dp safe zone |
| Native splash | `drawable/launch_background.xml`, `drawable-nodpi/splash_logo.png` | A centred 384px bitmap on `@color/splash_background` (`#F7F5FB`), never scaled or cropped |
| Dashboard | `hessa_admin/web/icons/Icon-192.png`, `Icon-512.png`, `favicon.png` | The mark, square |

The generator is `/tmp/brand.py` in the build sandbox and is not part of this
repository; the outputs above are committed so the build never depends on it.

## Where the mark appears in the app

- `lib/core/brand.dart`: `BrandMark` (square, `BoxFit.contain`) and
  `BrandBackground` (wash + white scrim, content on top).
- Role select header, login screen, the start/splash screen, and the app bar of
  the student and teacher home screens.

## Contrast

Worst-case background under the wash is `rgb(240,238,245)`: body ink
`#14231F` is 14.2:1, secondary text `#5A6A63` is 5.0:1. `AppColors.muted` was
moved from `#6B7A74` (3.9:1 on the wash) to `#5A6A63` so secondary text passes
AA on every screen that shows the wash. All green surfaces and white cards are
opaque, so no white text ever sits on the image itself.
