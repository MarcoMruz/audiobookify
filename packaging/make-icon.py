"""Draw the app icon and build Assets.xcassets/AppIcon.appiconset.

Generated rather than hand-drawn so it is reproducible and reviewable in a
diff. Run with the CLI's interpreter:

    cli/.venv/bin/python packaging/make-icon.py

The mark is an open book with equalizer bars rising from it: "a book you listen
to", in one silhouette. Deliberately conventional — an icon that has to be
explained is not doing its job, and for an app asking someone to trust an
unfamiliar download, familiar shapes are the point.

The iPhone gets its own renders (``--ios``): iOS masks the icon itself, so the
gradient runs edge to edge, plus the dark and tinted variants iOS 18 and later
ask for, and the mark on its own for the launch screen and its animation.

Equalizer bars rather than concentric arcs, which was the first attempt: arcs
read as the WiFi glyph, and suggesting a network connection is exactly the wrong
thing for an app whose whole promise is that it works offline.
"""

from __future__ import annotations

import math
import shutil
import subprocess
from pathlib import Path

import Quartz
from CoreFoundation import CFURLCreateWithFileSystemPath, kCFURLPOSIXPathStyle

CANVAS = 1024.0
#: macOS icons since Big Sur sit on an 824 pt rounded square inside a 1024 pt
#: canvas. The margin is not empty space to fill -- the system relies on it for
#: alignment against every other icon in the Dock.
ART = 824.0
MARGIN = (CANVAS - ART) / 2.0
CORNER = ART * 0.2237

#: Indigo to violet. Calm rather than loud, and dark enough that the white mark
#: keeps its contrast at 16 pt.
TOP_COLOUR = (0.294, 0.243, 0.800)
BOTTOM_COLOUR = (0.478, 0.239, 0.847)

ICON_SIZES = [16, 32, 64, 128, 256, 512, 1024]
#: (filename size, scale) pairs Apple expects in a macOS appiconset.
ICONSET = [
    (16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2),
    (256, 1), (256, 2), (512, 1), (512, 2),
]


def rounded_rect(context, x, y, width, height, radius):
    Quartz.CGContextBeginPath(context)
    Quartz.CGContextMoveToPoint(context, x + radius, y)
    Quartz.CGContextAddArcToPoint(context, x + width, y, x + width, y + radius, radius)
    Quartz.CGContextAddArcToPoint(context, x + width, y + height,
                                  x + width - radius, y + height, radius)
    Quartz.CGContextAddArcToPoint(context, x, y + height, x, y + height - radius, radius)
    Quartz.CGContextAddArcToPoint(context, x, y, x + radius, y, radius)
    Quartz.CGContextClosePath(context)


def draw_background(context):
    space = Quartz.CGColorSpaceCreateDeviceRGB()
    gradient = Quartz.CGGradientCreateWithColorComponents(
        space,
        (*BOTTOM_COLOUR, 1.0, *TOP_COLOUR, 1.0),
        (0.0, 1.0), 2,
    )

    Quartz.CGContextSaveGState(context)
    rounded_rect(context, MARGIN, MARGIN, ART, ART, CORNER)
    Quartz.CGContextClip(context)
    Quartz.CGContextDrawLinearGradient(
        context, gradient,
        Quartz.CGPointMake(0, MARGIN),
        Quartz.CGPointMake(0, MARGIN + ART), 0)
    Quartz.CGContextRestoreGState(context)


#: Deep indigo for the dark variant: the same family as the light one, dark
#: enough to sit among other dark-mode icons without glowing.
DARK_TOP_COLOUR = (0.110, 0.094, 0.290)
DARK_BOTTOM_COLOUR = (0.169, 0.098, 0.353)
#: The mark on a dark icon: a pale violet, not white, as iOS's own dark icons do.
DARK_MARK = (0.800, 0.745, 1.0)


def draw_full_background(context, top, bottom):
    """Edge to edge: iOS applies its own rounded mask."""
    space = Quartz.CGColorSpaceCreateDeviceRGB()
    gradient = Quartz.CGGradientCreateWithColorComponents(
        space, (*bottom, 1.0, *top, 1.0), (0.0, 1.0), 2)
    Quartz.CGContextDrawLinearGradient(
        context, gradient, Quartz.CGPointMake(0, 0), Quartz.CGPointMake(0, CANVAS), 0)


def draw_book(context):
    """Two pages, tapering toward a spine gap that runs the full height.

    Three earlier attempts are worth recording, because each failed as a
    different familiar object:

      * two page shapes meeting at a point  -> a stray "bowtie" below the spine
      * equal dips top and bottom           -> a wavy ribbon
      * one solid outline with a V notch    -> an envelope

    The envelope was the instructive one. A single filled mass cannot read as a
    book however its top edge is shaped; what makes a book a book is *two
    planes*. So the spine gap runs the whole height, and each page tapers
    toward it — shorter at the spine, taller at the outer edge — which is the
    perspective the eye expects from an open book.
    """
    centre = CANVAS / 2.0
    gap = 30.0
    outer_x = 246.0
    outer_top, inner_top = 512.0, 424.0
    outer_bottom, inner_bottom = 296.0, 286.0

    for direction in (-1, 1):
        def x(value):
            return centre + direction * value

        Quartz.CGContextBeginPath(context)
        Quartz.CGContextMoveToPoint(context, x(gap / 2), inner_top)
        # Top edge, bowing gently upward toward the outer corner.
        Quartz.CGContextAddCurveToPoint(
            context,
            x(gap / 2 + 90), inner_top + 40,
            x(centre - outer_x - 90), outer_top + 12,
            x(centre - outer_x), outer_top)
        # Softly rounded outer edge.
        Quartz.CGContextAddQuadCurveToPoint(
            context,
            x(centre - outer_x + 14), (outer_top + outer_bottom) / 2,
            x(centre - outer_x), outer_bottom)
        # Base, almost level: the book is resting on something.
        Quartz.CGContextAddCurveToPoint(
            context,
            x(centre - outer_x - 90), outer_bottom - 8,
            x(gap / 2 + 90), inner_bottom + 6,
            x(gap / 2), inner_bottom)
        Quartz.CGContextClosePath(context)
        Quartz.CGContextFillPath(context)


def draw_equalizer(context):
    """Bars rising above the book. Universally audio; never a network."""
    heights = (150.0, 250.0, 186.0, 104.0)
    width = 62.0
    spacing = 96.0
    base = 566.0

    total = spacing * (len(heights) - 1)
    start_x = CANVAS / 2.0 - total / 2.0

    for index, height in enumerate(heights):
        x = start_x + index * spacing - width / 2.0
        rounded_rect(context, x, base, width, height, width / 2.0)
        Quartz.CGContextFillPath(context)


def render(path: Path) -> None:
    context = new_canvas()
    draw_background(context)
    Quartz.CGContextSetRGBFillColor(context, 1, 1, 1, 1)
    draw_mark(context)
    save(context, path)


def new_canvas(opaque: bool = False):
    space = Quartz.CGColorSpaceCreateDeviceRGB()
    alpha = Quartz.kCGImageAlphaNoneSkipLast if opaque else Quartz.kCGImageAlphaPremultipliedLast
    return Quartz.CGBitmapContextCreate(None, int(CANVAS), int(CANVAS), 8, 0, space, alpha)


def draw_mark(context, bars: bool = True, book: bool = True):
    """The book and its bars, in the fill colour already set."""
    # The mark's mass sits low (the book is the heavy part), so it is nudged
    # down a little from where the numbers alone would put it. Geometric centre
    # and optical centre are not the same thing.
    # Scaled up about the canvas centre: the mark was leaving more margin than
    # the 824 pt art area asks for, which costs legibility at 16 and 32 pt where
    # the icon actually gets used.
    Quartz.CGContextSaveGState(context)
    Quartz.CGContextTranslateCTM(context, CANVAS / 2.0, CANVAS / 2.0 - 24)
    Quartz.CGContextScaleCTM(context, 1.14, 1.14)
    Quartz.CGContextTranslateCTM(context, -CANVAS / 2.0, -CANVAS / 2.0)
    if bars:
        draw_equalizer(context)
    if book:
        draw_book(context)
    Quartz.CGContextRestoreGState(context)


def save(context, path: Path) -> None:
    image = Quartz.CGBitmapContextCreateImage(context)
    url = CFURLCreateWithFileSystemPath(None, str(path), kCFURLPOSIXPathStyle, False)
    destination = Quartz.CGImageDestinationCreateWithURL(url, "public.png", 1, None)
    Quartz.CGImageDestinationAddImage(destination, image, None)
    Quartz.CGImageDestinationFinalize(destination)


#: A touch larger than on the Mac, where the mark sits inside an 824 pt tile:
#: iOS's rounded mask takes the corners, so the mark keeps clear of the edges
#: rather than being scaled to the full canvas (which crowded them).
IOS_MARK_SCALE = 1.06


def render_ios_icon(path: Path, variant: str) -> None:
    """light / dark: opaque, edge to edge. tinted: a white mark iOS recolours."""
    context = new_canvas(opaque=variant != "tinted")
    if variant == "light":
        draw_full_background(context, TOP_COLOUR, BOTTOM_COLOUR)
        Quartz.CGContextSetRGBFillColor(context, 1, 1, 1, 1)
    elif variant == "dark":
        draw_full_background(context, DARK_TOP_COLOUR, DARK_BOTTOM_COLOUR)
        Quartz.CGContextSetRGBFillColor(context, *DARK_MARK, 1)
    else:
        Quartz.CGContextSetRGBFillColor(context, 1, 1, 1, 1)
    Quartz.CGContextSaveGState(context)
    Quartz.CGContextTranslateCTM(context, CANVAS / 2.0, CANVAS / 2.0)
    Quartz.CGContextScaleCTM(context, IOS_MARK_SCALE, IOS_MARK_SCALE)
    Quartz.CGContextTranslateCTM(context, -CANVAS / 2.0, -CANVAS / 2.0)
    draw_mark(context)
    Quartz.CGContextRestoreGState(context)
    save(context, path)


def render_mark(path: Path, bars: bool = True) -> None:
    """The white mark alone, on a clear canvas the same size as the icon, so
    the launch screen and the animation line up with it exactly."""
    context = new_canvas()
    Quartz.CGContextSetRGBFillColor(context, 1, 1, 1, 1)
    draw_mark(context, bars=bars)
    save(context, path)


def build_ios_assets(target: Path) -> None:
    icon = target / "AppIcon.appiconset"
    for folder in (icon, target / "LaunchMark.imageset", target / "LaunchBook.imageset",
                   target / "LaunchBackground.colorset"):
        if folder.exists():
            shutil.rmtree(folder)
        folder.mkdir(parents=True)

    for variant in ("light", "dark", "tinted"):
        render_ios_icon(icon / f"icon-{variant}.png", variant)
    (icon / "Contents.json").write_text("""{
  "images": [
    {"filename": "icon-light.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"},
    {"appearances": [{"appearance": "luminosity", "value": "dark"}],
     "filename": "icon-dark.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"},
    {"appearances": [{"appearance": "luminosity", "value": "tinted"}],
     "filename": "icon-tinted.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}
  ],
  "info": {"author": "xcode", "version": 1}
}
""")

    # At 3x the 1024 px canvas is 341 pt: the mark comes out icon-sized on the
    # launch screen instead of filling it.
    for name, bars in (("LaunchMark", True), ("LaunchBook", False)):
        render_mark(target / f"{name}.imageset" / f"{name}.png", bars=bars)
        (target / f"{name}.imageset" / "Contents.json").write_text(f"""{{
  "images": [{{"filename": "{name}.png", "idiom": "universal", "scale": "3x"}}],
  "info": {{"author": "xcode", "version": 1}}
}}
""")

    # The top of the icon's gradient: the colour the launch screen fills with.
    red, green, blue = TOP_COLOUR
    (target / "LaunchBackground.colorset" / "Contents.json").write_text(f"""{{
  "colors": [{{"color": {{"color-space": "srgb", "components": {{
    "red": "{red:.3f}", "green": "{green:.3f}", "blue": "{blue:.3f}", "alpha": "1.000"}}}},
    "idiom": "universal"}}],
  "info": {{"author": "xcode", "version": 1}}
}}
""")
    (target / "Contents.json").write_text('{\n  "info": {"version": 1, "author": "xcode"}\n}\n')


def build_appiconset(master: Path, target: Path) -> None:
    if target.exists():
        shutil.rmtree(target)
    target.mkdir(parents=True)

    images = []
    for size, scale in ICONSET:
        pixels = size * scale
        name = f"icon_{size}x{size}{'@2x' if scale == 2 else ''}.png"
        subprocess.run(
            ["sips", "-z", str(pixels), str(pixels), str(master),
             "--out", str(target / name)],
            check=True, capture_output=True)
        images.append(
            f'    {{"size":"{size}x{size}","idiom":"mac",'
            f'"filename":"{name}","scale":"{scale}x"}}')

    (target / "Contents.json").write_text(
        "{\n  \"images\": [\n" + ",\n".join(images)
        + "\n  ],\n  \"info\": {\"version\": 1, \"author\": \"xcode\"}\n}\n")


if __name__ == "__main__":
    import sys

    here = Path(__file__).resolve().parent
    if "--ios" in sys.argv:
        assets = here.parent / "ios" / "Shared" / "Assets.xcassets"
        build_ios_assets(assets)
        print(f"wrote {assets}")
        raise SystemExit
    master = here / "icon-1024.png"
    render(master)
    print(f"wrote {master}")

    appiconset = here.parent / "app" / "Audiobookify" / "Assets.xcassets" / "AppIcon.appiconset"
    build_appiconset(master, appiconset)

    contents = appiconset.parent / "Contents.json"
    contents.write_text('{\n  "info": {"version": 1, "author": "xcode"}\n}\n')
    print(f"wrote {appiconset} ({len(ICONSET)} sizes)")
