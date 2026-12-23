# Roman Aerial

I wanted to see how much of [this picture of the Milky Way](https://science.nasa.gov/asset/roman/galactic-center/) would fit on a 4K screen. Turns out the Nancy Grace Roman Space Telescope got about 1,267 screens' worth of pixels in that one image.

So I made one of those Mac wallpapers that slowly pans and zooms while your computer's locked. When you log in, it slows to a stop and whatever part of the picture you're looking at becomes your wallpaper.

I made the first loop five minutes long. That felt way too short, so this one's 30 minutes. It's 4K at 60 fps with 10-bit HDR.

[**Download for Mac**](https://github.com/jonathanlinford/roman-aerial/releases/download/v1.0.0/Roman-Aerial-Mac.zip) · [Interactive map](https://jonathanlinford.github.io/roman-aerial/) · [See the screenshots](#what-it-looks-like)

[![Map of the 30-minute flight through the Galactic Center. The cyan path passes the golden core at 02:55, a dark dust lane at 06:55, a blue-white star at 11:32, an amber star at 16:11, a blue star field at 21:55 and twin clusters at 26:10.](docs/flight-path.png)](https://jonathanlinford.github.io/roman-aerial/)

Those little gold boxes are the size of the whole screen when you're zoomed all the way in. The dashed box is where you start. The blue line follows the center of the screen.

[Click around the map](https://jonathanlinford.github.io/roman-aerial/) or hit Play 30× to see the whole route in a minute. You can also save the [PNG](docs/flight-path.png) or [open the map offline](docs/index.html).

## Get the movie

[Grab the zip](https://github.com/jonathanlinford/roman-aerial/releases/download/v1.0.0/Roman-Aerial-Mac.zip), unzip it somewhere you want to keep it, and run `Download.command`. If you're already in Terminal, `python3 download.py` does the same thing.

The movie's 12.44 GB, so I had to split it into [12 parts](https://github.com/jonathanlinford/roman-aerial/releases/tag/v1.0.0). The downloader puts them back together and checks the SHA-256 of each part and the finished movie. Run it again if the download gets interrupted. You'll need Python 3.9+, curl and about 16 GB of free space.

If you just want to watch it, open `Renderer/Roman-30.mov` in QuickTime. Downloading it leaves your wallpaper alone.

## Use it as an Aerial

This part's experimental. I built it for macOS 27. Apple doesn't have a public way to add your own Aerial, so the installer edits your user account's wallpaper catalog. A macOS update could undo that or change how it works.

You'll need Xcode Command Line Tools. The installer expects your wallpaper and screen saver to be linked, with the same settings across displays and Spaces.

1. Close System Settings and run `./Install.command` from the folder you unzipped. It'll back up your settings, make a thumbnail, set Roman as your wallpaper and screen saver, and restart the wallpaper processes.
2. Press Control–Command–Q to lock your Mac. Give it a few seconds, then log back in.

Leave the folder where it is while you're using the wallpaper. You don't need an admin password, and nothing gets added to your login items.

To take it off, run `./Restore.command`. If you're still using Roman, it'll switch you back to your old wallpaper. The backups are in `~/Library/Application Support/Roman Aerial/`.

## What it looks like

These are frames from the actual screen saver. Each row starts with the wider view on the left and shows how far it zooms in on the right.

[![Twelve frames from the screen saver, paired by region. The camera moves from the golden center of the Milky Way through dark dust, past a blue-white star and an amber star, and into a field of blue stars and two small clusters.](docs/sequence.png)](docs/sequence.png)

The screenshots are SDR. You'll see the HDR highlights in the movie on a supported display.

## Render the movie yourself

I used an M5 Pro running macOS 27.2.1. If you want to change the route or the colors, you'll need an Apple silicon Mac with Metal and hardware support for HEVC Main 10 temporal layers. You'll also need Xcode Command Line Tools, Python 3, an internet connection and about 20 GB of free space.

```sh
git clone https://github.com/jonathanlinford/roman-aerial.git
cd roman-aerial
./Renderer/Movie.command
open Renderer/Roman-30.mov
```

The first run downloads the wide shot from NASA and saves the higher resolution tiles from STScI. It takes 108,000 frames to get back to the start.

## How the flight works

I wanted to zoom in as far as I could without ever going below 4K. At 11:32, [the renderer](Renderer/Render.swift) has 3,968 pixels across to work with. A 4K screen needs 3,840. As the camera gets closer, it switches to more detailed tiles.

[The route](Renderer/route.csv) has 90 rows. Each row gives the center of the frame (x, y) and its width in pixels from the original mosaic. I spaced the points 20 seconds apart and used a periodic cubic spline so the camera comes back to the start at the same speed and in the same direction.

The published image is SDR. I used [a Metal shader](Renderer/Flight.metal) to bring the highlights up to 1,000 nits on an HDR display. That's my take on how it should look. All the stars are in the original picture.

The video uses Rec. 2020 PQ. VideoToolbox encodes it as HEVC Main 10 with a 15 fps base layer. The extra temporal layers are what let macOS slow it down when you log in.

## Credits

Image by NASA, STScI, Caltech/IPAC. Image processing by Alyssa Pagan (STScI), Joseph DePasquale (STScI), Robert L. Hurt (Caltech/IPAC), Dario Fadda (STScI) and Maxime Rizzo (NASA-GSFC).

[Original image and permissions](https://www.stsci.edu/contents/media/images/01M8PYYY8JHFNCGTSHXPYW0YYF) · [STScI content use policy](https://www.stsci.edu/copyright) · [NASA media guidelines](https://www.nasa.gov/nasa-brand-center/images-and-media/)

I used [AerialSwap’s technical notes](https://github.com/mxpalm/AerialSwap/blob/main/docs/TECHNICAL.md) to figure out how to get macOS to play the video. I made this independently. NASA, STScI, Caltech and Apple haven't sponsored or endorsed it.
