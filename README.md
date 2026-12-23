# Roman Aerial

A 30-minute flight through the center of the Milky Way for the macOS lock screen. On unlock, Apple’s Aerials player slows the motion to a stop and leaves that view on your desktop.

Every star comes from [one 10.5-gigapixel mosaic](https://science.nasa.gov/asset/roman/galactic-center/) by NASA’s Nancy Grace Roman Space Telescope. The camera follows a continuous loop in **4K at 60 fps with 10-bit HDR**.

[![Map of the 30-minute flight through the Galactic Center. The cyan path passes the golden core at 02:55, a dark dust lane at 06:55, a blue-white star at 11:32, an amber star at 16:11, a blue star field at 21:55 and twin clusters at 26:10.](docs/flight-path.png)](https://jonathanlinford.github.io/roman-aerial/)

The cyan line tracks the center of the frame. The dashed rectangle is the opening view. Each small gold box shows the entire 4K frame at the closest approach.

[Explore the interactive flight map](https://jonathanlinford.github.io/roman-aerial/) · [View the full-size PNG](docs/flight-path.png)

Select a landmark, drag the timeline, or play the whole trip in one minute at 30×. The [standalone map](docs/index.html) also works offline.

## Render the movie

Use an Apple silicon Mac with the Xcode Command Line Tools, Python 3, a network connection, and about 20 GB of free space. The renderer requires Metal and a hardware HEVC Main 10 encoder with temporal layers. Development used macOS 27.2.1 on an M5 Pro.

```sh
git clone https://github.com/jonathanlinford/roman-aerial.git
cd roman-aerial
./Renderer/Movie.command
open Renderer/Roman-30.mov
```

The first run fetches a wide image from NASA and caches detail tiles from STScI. It renders 108,000 unique frames. You can watch the result in QuickTime without changing any wallpaper settings.

## Use it as an Aerial

**Optional, experimental, macOS 27 only.** The installer edits the current user’s undocumented Aerials catalog. It supports a linked wallpaper and screen saver with no per-display or per-Space overrides. Close System Settings first. Keep this folder in place while Roman is installed.

Run `./Install.command` from the repository root. It creates a thumbnail, backs up the catalog and current selection, adds Roman, selects it for both surfaces, and restarts the user’s wallpaper processes. Press Control–Command–Q to try it. No administrator access or login item is required.

Run `./Restore.command` to remove the custom entry and restore the previous selection if Roman is still active. Backups live in `~/Library/Application Support/Roman Aerial/`. A macOS update can replace the catalog or change its format.

## How the flight works

- [90 camera control points](Renderer/route.csv) give the center X, center Y and view width in original mosaic pixels. A periodic cubic spline connects them at 20-second intervals and matches motion at the loop boundary.
- [The renderer](Renderer/Render.swift) blends overlapping resolutions as it zooms. The narrowest view is 3,968 source pixels across for 3,840 output pixels.
- [The Metal shader](Renderer/Flight.metal) converts the published SDR composite into a Rec. 2020 PQ grade with highlights up to 1,000 nits. Brightness is an artistic interpretation. No artificial stars or simulated depth were added.
- VideoToolbox encodes HEVC Main 10 with a 15 fps base layer. The extra temporal layers let the system slow down on unlock.

## Credits

Image by NASA, STScI, Caltech/IPAC. Image processing by Alyssa Pagan (STScI), Joseph DePasquale (STScI), Robert L. Hurt (Caltech/IPAC), Dario Fadda (STScI) and Maxime Rizzo (NASA-GSFC).

[Original image and permissions](https://www.stsci.edu/contents/media/images/01M8PYYY8JHFNCGTSHXPYW0YYF) · [STScI content use policy](https://www.stsci.edu/copyright) · [NASA media guidelines](https://www.nasa.gov/nasa-brand-center/images-and-media/)

The installation approach draws on [AerialSwap’s technical notes](https://github.com/mxpalm/AerialSwap/blob/main/docs/TECHNICAL.md). This is an independent project with no affiliation with or endorsement by NASA, STScI, Caltech or Apple.
