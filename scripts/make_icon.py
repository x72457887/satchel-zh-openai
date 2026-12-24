#!/usr/bin/env python3
"""Draws the Satchel app icon: a cream satchel on a warm orange rounded square.
Needs Pillow. Writes Resources/AppIcon.png (1024 px) and Resources/AppIcon.icns."""
import os
import sys
from PIL import Image, ImageChops, ImageDraw, ImageFilter

S = 2048            # draw large, then shrink for smooth edges
OUT = sys.argv[1] if len(sys.argv) > 1 else "Resources"


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


# --- background: rounded square with a warm gradient
body = Image.new("RGBA", (S, S), (0, 0, 0, 0))
mask = Image.new("L", (S, S), 0)
ImageDraw.Draw(mask).rounded_rectangle((200, 200, S - 200, S - 200), radius=370, fill=255)
top, bottom = (255, 184, 96), (222, 84, 24)
grad = Image.new("RGBA", (S, S))
gd = ImageDraw.Draw(grad)
for y in range(S):
    t = max(0, min(1, (y - 200) / (S - 400)))
    gd.line((0, y, S, y), fill=lerp(top, bottom, t) + (255,))
body.paste(grad, (0, 0), mask)
# soft highlight in the upper left
glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
ImageDraw.Draw(glow).ellipse((300, 220, 1500, 1200), fill=(255, 230, 190, 70))
glow = glow.filter(ImageFilter.GaussianBlur(160))
glow.putalpha(ImageChops.multiply(glow.getchannel("A"), mask))
body = Image.alpha_composite(body, glow)

# --- shadow under the square
shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
shadow.paste((80, 30, 0, 120), (0, 40), mask)
shadow = shadow.filter(ImageFilter.GaussianBlur(36))

# --- the satchel
cream, cream_dark, ink = (255, 244, 226, 255), (246, 214, 172, 255), (196, 84, 22, 255)
glyph = Image.new("RGBA", (S, S), (0, 0, 0, 0))
d = ImageDraw.Draw(glyph)
# handle
d.arc((770, 470, 1278, 960), start=180, end=360, fill=cream, width=74)
d.ellipse((770 - 3, 700, 770 + 71, 774), fill=cream)
d.ellipse((1278 - 71, 700, 1278 + 3, 774), fill=cream)
# bag body
d.rounded_rectangle((500, 760, 1548, 1520), radius=150, fill=cream)
# flap
d.rounded_rectangle((500, 760, 1548, 1180), radius=150, fill=cream_dark)
d.rectangle((500, 760, 1548, 900), fill=cream_dark)
# flap edge line
d.arc((560, 700, 1488, 1330), start=20, end=160, fill=ink, width=0)
d.line((560, 1180, 1488, 1180), fill=(232, 190, 140, 255), width=10)
# side pockets
d.rounded_rectangle((560, 1260, 800, 1460), radius=60, fill=cream_dark)
d.rounded_rectangle((1248, 1260, 1488, 1460), radius=60, fill=cream_dark)
# buckle
d.rounded_rectangle((938, 1090, 1110, 1290), radius=48, fill=ink)
d.rounded_rectangle((986, 1138, 1062, 1242), radius=22, fill=(255, 205, 150, 255))
# shadow of the glyph
gshadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
gshadow.paste((120, 40, 0, 110), (0, 26), glyph.getchannel("A"))
gshadow = gshadow.filter(ImageFilter.GaussianBlur(22))

icon = Image.alpha_composite(shadow, body)
icon = Image.alpha_composite(icon, gshadow)
icon = Image.alpha_composite(icon, glyph)
icon = icon.resize((1024, 1024), Image.LANCZOS)

os.makedirs(OUT, exist_ok=True)
icon.save(os.path.join(OUT, "AppIcon.png"))
try:
    icon.save(os.path.join(OUT, "AppIcon.icns"), format="ICNS", sizes=[(16, 16), (32, 32), (64, 64), (128, 128), (256, 256), (512, 512), (1024, 1024)])
except Exception as error:  # the build script can also make the .icns on a Mac
    print("could not write .icns here:", error)
print("icon written to", OUT)
