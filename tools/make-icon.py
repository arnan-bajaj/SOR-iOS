#!/usr/bin/env python3
"""Draws the app icon for both apps: the team's gear, S and wings as clean shapes, measured off the logo.
Dark (blue to red) is the one the App Store shows; light is on white. The Home Screen picks by the phone's theme.
Needs Pillow and Chrome (CHROME=path if it isn't found).
  python3 tools/make-icon.py                      # SOR/Resources/Assets.xcassets/AppIcon.appiconset
  python3 tools/make-icon.py ../SOR-Android       # also app/src/main/res in that folder"""
import json, math, os, pathlib, shutil, subprocess, sys, tempfile
from PIL import Image
ROOT = pathlib.Path(__file__).resolve().parent.parent
CHROME = os.environ.get("CHROME") or next(p for p in ("/opt/pw-browsers/chromium", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", shutil.which("chromium"), shutil.which("google-chrome")) if p and os.path.exists(p))

# MARK: The emblem, around 0,0. The logo's gear has 11 teeth, r 230; its S is 210 wide
def gear(hole=0):
    pts = []
    for i in range(11):
        for da, r in ((-13.2, 180), (-7, 230), (7, 230), (13.2, 180)):
            t = math.radians(-88.5 + i * 360 / 11 + da); pts.append(f"{r * math.cos(t):.2f},{r * math.sin(t):.2f}")
    ring = f"M{hole},0 A{hole},{hole} 0 1 0 {-hole},0 A{hole},{hole} 0 1 0 {hole},0Z" if hole else ""
    return f"M{' L'.join(pts)}Z{ring}"
def draw_gear(fill, hole=0): return f'<path d="{gear(hole)}" fill="{fill}" fill-rule="evenodd" stroke="{fill}" stroke-width="9" stroke-linejoin="round"/>'
def draw_s(color, k): return f'<path d="M105,-83.5 H-40 A42,42 0 0 0 -40,0.5 H40 A42,42 0 0 1 40,84.5 H-105" fill="none" stroke="{color}" stroke-width="47" transform="scale({k})"/>'
def wings(color, bar):
    """Four stripes a side, running off the edge, behind a slanted bar"""
    x = lambda y: 254 - .25 * (y + 178)
    out = ""
    for side in (1, -1):
        for i in range(4):
            y = -178 + i * 111
            out += f'<path transform="scale({side},1)" d="M{x(y) + 64:.2f},{y} H620 V{y + 71} H{x(y + 71) + 64:.2f}Z" fill="{color}"/>'
        out += f'<path transform="scale({side},1)" d="M{x(-178) + 38:.2f},-178 h26 L{x(226) + 64:.2f},226 h-26Z" fill="{bar}"/>'
    return f'<g transform="translate(0,46)">{out}</g>'

DEFS = """<defs>
<linearGradient id="silver" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff"/><stop offset="1" stop-color="#d9dce4"/></linearGradient>
<linearGradient id="night" x1="0" y1="0" x2="1024" y2="1024" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#21457F"/><stop offset=".5" stop-color="#1B1C2C"/><stop offset="1" stop-color="#4E1218"/></linearGradient>
<linearGradient id="paper" x1="0" y1="0" x2="0" y2="1024" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#fff"/><stop offset="1" stop-color="#E9EBF0"/></linearGradient>
<linearGradient id="coal" x1="0" y1="0" x2="0" y2="1024" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#2b2b2b"/><stop offset="1" stop-color="#0c0c0c"/></linearGradient>
<radialGradient id="lamp" cx="512" cy="0" r="819" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#fff" stop-opacity=".12"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></radialGradient>
<filter id="sh" x="-30%" y="-30%" width="160%" height="170%"><feDropShadow dx="0" dy="10" stdDeviation="14" flood-color="#000" flood-opacity=".38"/></filter>
<mask id="cut" maskUnits="userSpaceOnUse" x="-800" y="-800" width="1600" height="1600"><rect x="-800" y="-800" width="1600" height="1600" fill="#fff"/>""" + draw_s("#000", 1.12) + "</mask></defs>"
RED = "#C90812"
ART = {  # background fills, then the emblem
    "light": (["paper"], wings(RED, "#2b2c31") + draw_gear("#17181c", 138) + '<circle r="139" fill="#fff"/>' + draw_s(RED, .94)),
    "dark": (["night", "lamp"], wings("#D81824", "#E9EBF0") + f'<g filter="url(#sh)">{draw_gear("url(#silver)")}</g>' + draw_s(RED, 1.12)),
    "tinted": (["coal"], wings("#8a8a8a", "#d8d8d8") + f'<g mask="url(#cut)">{draw_gear("#fff")}</g>'),
    "mono": ([], f'<g mask="url(#cut)">{draw_gear("#fff")}</g>'),  # Android's themed icons: the shape only, the phone colours it
}

def render(name, back=True, front=True, edge=0):
    """1024 points across, and `edge` more on every side; 2048 pixels"""
    fills, emblem = ART[name]; size = 1024 + 2 * edge
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{-edge} {-edge} {size} {size}" width="2048" height="2048" style="display:block">{DEFS}'
    if back: svg += "".join(f'<rect x="{-edge}" y="{-edge}" width="{size}" height="{size}" fill="url(#{f})"/>' for f in fills)
    if front: svg += f'<g transform="translate(512,512) scale(1.27)">{emblem}</g>'
    with tempfile.TemporaryDirectory() as d:
        page, shot = f"{d}/i.html", f"{d}/i.png"
        open(page, "w").write(f'<body style="margin:0;background:transparent">{svg}</svg>')
        subprocess.run([CHROME, "--headless", "--no-sandbox", "--hide-scrollbars", "--default-background-color=00000000", "--window-size=2048,2048", f"--screenshot={shot}", page], check=True, capture_output=True)
        return Image.open(shot).convert("RGBA")
def size(im, px): return im.resize((px, px), Image.LANCZOS)

# MARK: iPhone. Every size is listed so the App Store's picture (1024) can be the dark one while the Home Screen's light one is light
icons = ROOT / "SOR/Resources/Assets.xcassets/AppIcon.appiconset"
for f in icons.glob("*.png"): f.unlink()
images, looks = [], {n: render(n) for n in ("light", "dark", "tinted")}
for points, scales in ((20, (2, 3)), (29, (2, 3)), (38, (2, 3)), (40, (2, 3)), (60, (2, 3)), (64, (2, 3)), (68, (2,)), (76, (2,)), (83.5, (2,)), (1024, (1,))):
    for scale in scales:
        px = round(points * scale)
        for look in looks:
            art = "dark" if px == 1024 and look == "light" else look
            file = f"{art}-{px}.png"
            size(looks[art], px).convert("RGB").save(icons / file, optimize=True)
            one = {"filename": file, "idiom": "universal", "platform": "ios", "scale": f"{scale}x", "size": f"{points}x{points}"}
            if px == 1024: del one["scale"]
            if look != "light": one["appearances"] = [{"appearance": "luminosity", "value": look}]
            images.append(one)
(icons / "Contents.json").write_text(json.dumps({"images": images, "info": {"author": "xcode", "version": 1}}, indent=2) + "\n")

# MARK: Android. Two layers, 108dp with the middle 72dp showing; the night folders are used when the phone is in dark theme
if len(sys.argv) > 1:
    res = pathlib.Path(sys.argv[1]) / "app/src/main/res"
    for look, night in (("light", ""), ("dark", "night-")):
        back, front = render(look, front=False, edge=256), render(look, back=False, edge=256)
        for density, px in (("mdpi", 108), ("hdpi", 162), ("xhdpi", 216), ("xxhdpi", 324), ("xxxhdpi", 432)):
            d = res / f"mipmap-{night}{density}"; d.mkdir(exist_ok=True)
            size(back, px).convert("RGB").save(d / "ic_launcher_background.webp", quality=95, method=6)
            size(front, px).save(d / "ic_launcher_foreground.webp", lossless=True, method=6)
    mono = render("mono", edge=256)
    size(mono, 432).save(res / "mipmap-xxxhdpi/ic_launcher_monochrome.webp", lossless=True, method=6)
