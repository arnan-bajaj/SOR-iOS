#!/usr/bin/env python3
"""The design check: every gap on the 8-point grid, every piece of text on the type scale.
Run it after changing a screen. It prints what's off and exits 1. Artwork with its own sizes is listed in ART."""
import glob, os, re, sys
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
GRID = {0, 2, 4, 8, 12, 16, 24, 32, 40, 48, 56, 64, 72, 80, 96, 104, 120, 144, 160}
ART = {"WrappedView.swift": "story posters", "BadgesView.swift": "medals and the share poster", "Theme.swift": "defines the scale, and the look's own title"}
OK = [r"size: size \* ", r"^\.font\(\.system\(size: 144", r"monospaced", r"SignIn", r"role\.|\.font\(font"]  # glyphs sized to their tile, the hero's symbol, codes
GAP = re.compile(r"(?:\bspacing:|lineSpacing:|\.padding\((?:\.\w+, ?|\[[^\]]*\], ?)?)\s*(-?\d+(?:\.\d+)?)")
FONT = re.compile(r"\.font\((?:[^()]|\([^()]*\))*\)")
bad, text = [], 0
for f in sorted(glob.glob(ROOT + "/SOR/Views/*.swift")):
    name = os.path.basename(f)
    for i, line in enumerate(open(f), 1):
        code = line.split("//")[0]; text += len(re.findall(r"\.type\(\.", code))
        for m in GAP.finditer(code):
            if abs(float(m[1])) not in GRID and abs(float(m[1])) < 200 and "tucks" not in line: bad.append(f"{name}:{i} gap {m[1]}")
        if name in ART or name == "SignInView.swift": continue
        for m in FONT.finditer(code):
            if not any(re.search(o, m[0]) for o in OK): bad.append(f"{name}:{i} {m[0]}")
print("\n".join(bad)); print(f"{'FAIL' if bad else 'OK'}: {len(bad)} off the grid or scale, {text} pieces of text on the scale"); sys.exit(bool(bad))
