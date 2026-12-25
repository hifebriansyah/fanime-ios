#!/usr/bin/env python3
"""Writes the Lucide icons (as SVG, tinted by the app) into Fanime/Assets.xcassets, with the logo and the app icon.

    python3 tools/make_icons.py [path to a lucide-react package]

The icons come from lucide-react (default: ../guru-web/node_modules/lucide-react). The app icon needs Pillow (pip3 install pillow).
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LUCIDE = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT.parent / "guru-web/node_modules/lucide-react"
OUT = ROOT / "Fanime/Assets.xcassets"
ICONS = ["arrow-left", "arrow-up-down", "bookmark", "cast", "download", "maximize-2", "minimize-2", "pause", "picture-in-picture-2", "play", "search", "server", "settings", "skip-back", "skip-forward", "volume-2", "volume-x", "x"]
INFO = {"info": {"author": "xcode", "version": 1}}


def write(folder: Path, contents: dict) -> None:
    folder.mkdir(parents=True, exist_ok=True)
    (folder / "Contents.json").write_text(json.dumps(contents | INFO, indent=2) + "\n")


def lucide(name: str) -> str:
    source = (LUCIDE / f"dist/esm/icons/{name}.mjs").read_text()
    if alias := re.search(r"from ['\"]\./([\w-]+)\.mjs['\"]", source):
        return lucide(alias[1])
    shapes = re.findall(r'\[\s*"(\w+)",\s*\{(.*?)\}\s*\]', source, re.S)
    if not shapes:
        raise SystemExit(f"no shapes in {name}")
    body = "".join(
        f"<{tag} " + " ".join(f'{k}="{v}"' for k, v in re.findall(r'(\w+): "([^"]*)"', attrs) if k != "key") + "/>" for tag, attrs in shapes
    )
    return ('<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#000" stroke-width="2"'
            f' stroke-linecap="round" stroke-linejoin="round"><!-- Lucide "{name}" (https://lucide.dev, ISC License) -->{body}</svg>\n')


write(OUT, {})
for icon in ICONS:
    folder = OUT / f"{icon}.imageset"
    write(folder, {"images": [{"filename": f"{icon}.svg", "idiom": "universal"}],
                   "properties": {"preserves-vector-representation": True, "template-rendering-intent": "template"}})
    (folder / f"{icon}.svg").write_text(lucide(icon))

# the filled bookmark: the title is in the list
mark = lucide("bookmark").replace('fill="none"', 'fill="#000"')
write(OUT / "bookmark-filled.imageset", {"images": [{"filename": "bookmark-filled.svg", "idiom": "universal"}],
                                         "properties": {"preserves-vector-representation": True, "template-rendering-intent": "template"}})
(OUT / "bookmark-filled.imageset/bookmark-filled.svg").write_text(mark)

# the server's own logo (../fanime-web/logo.png), and the app icon: the logo on the page's dark back, with its edges made sharp again after growing
from PIL import Image  # noqa: E402

logo = Image.open(ROOT.parent / "fanime-web/logo.png").convert("RGBA")
write(OUT / "logo.imageset", {"images": [{"filename": "logo.png", "idiom": "universal"}], "properties": {"template-rendering-intent": "original"}})
logo.save(OUT / "logo.imageset/logo.png")
side = 960
big = logo.resize((side, side), Image.BICUBIC)
edge = big.getchannel("A").point(lambda a: max(0, min(255, (a - 128) * 5 + 128)))
solid = Image.new("RGB", logo.size, "#0aa86d")
solid.paste(logo.convert("RGB"), mask=logo.getchannel("A").point(lambda a: 255 if a > 200 else 0))
icon = Image.new("RGB", (1024, 1024), "#100f12")
icon.paste(solid.resize((side, side), Image.BICUBIC), ((1024 - side) // 2, (1024 - side) // 2), edge)
(OUT / "AppIcon.appiconset").mkdir(parents=True, exist_ok=True)
icon.save(OUT / "AppIcon.appiconset/icon.png")

write(OUT / "AppIcon.appiconset", {"images": [{"filename": "icon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}]})
print(f"wrote {len(ICONS)} icons and the app icon")
