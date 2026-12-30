#!/usr/bin/env python3
"""Generate the app icon and Play feature graphics (no external assets)."""
import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEAL = (14, 124, 102)
TEAL_DARK = (9, 92, 76)
TEAL_LIGHT = (20, 160, 133)
ORANGE = (245, 158, 11)
WHITE = (255, 255, 255)
INK = (18, 38, 34)

EN_BOLD = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
EN_REG = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
AR_BOLD = "/usr/share/fonts/truetype/noto/NotoSansArabic-Bold.ttf"
AR_REG = "/usr/share/fonts/truetype/noto/NotoSansArabic-Regular.ttf"


def font(path, size):
    if not os.path.exists(path):
        path = EN_BOLD
    return ImageFont.truetype(path, size)


def gradient(size, top, bottom):
    img = Image.new("RGB", size, top)
    draw = ImageDraw.Draw(img)
    for y in range(size[1]):
        t = y / max(size[1] - 1, 1)
        color = tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3))
        draw.line([(0, y), (size[0], y)], fill=color)
    return img


def draw_icon(size):
    scale = size / 512.0
    img = gradient((size, size), TEAL_LIGHT, TEAL_DARK)
    d = ImageDraw.Draw(img, "RGBA")

    def s(v):
        return v * scale

    # Soft circles in the background.
    d.ellipse([s(-90), s(-70), s(190), s(210)], fill=(255, 255, 255, 28))
    d.ellipse([s(350), s(330), s(610), s(590)], fill=(255, 255, 255, 22))

    # Receipt.
    x0, y0, x1, y1 = s(126), s(62), s(386), s(430)
    d.rounded_rectangle([x0, y0, x1, y1], radius=s(26), fill=WHITE)
    # Zigzag bottom edge.
    teeth = 8
    tw = (x1 - x0) / teeth
    for i in range(teeth):
        tx = x0 + i * tw
        d.polygon(
            [(tx, y1 - s(2)), (tx + tw / 2, y1 + s(22)), (tx + tw, y1 - s(2))],
            fill=WHITE,
        )
    # Receipt lines.
    for idx, width in enumerate([150, 190, 120]):
        ly = s(128 + idx * 52)
        d.rounded_rectangle(
            [s(166), ly, s(166 + width), ly + s(24)],
            radius=s(12),
            fill=(203, 224, 217),
        )
    d.rounded_rectangle(
        [s(166), s(292), s(346), s(316)], radius=s(12), fill=TEAL
    )

    # Orange divide badge.
    cx, cy, r = s(356), s(356), s(92)
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=ORANGE)
    d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=WHITE, width=max(2, int(s(10))))
    f = font(EN_BOLD, int(s(120)))
    d.text((cx, cy - s(6)), "÷", font=f, fill=WHITE, anchor="mm")

    # Three people dots.
    for i, color in enumerate([TEAL, ORANGE, (59, 130, 246)]):
        px = s(166 + i * 62)
        py = s(392)
        d.ellipse([px - s(22), py - s(22), px + s(22), py + s(22)], fill=color)
    return img


def save_icon():
    store_dir = os.path.join(ROOT, "store")
    os.makedirs(store_dir, exist_ok=True)
    draw_icon(512).save(os.path.join(store_dir, "icon-512.png"))
    sizes = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }
    for folder, size in sizes.items():
        out_dir = os.path.join(
            ROOT, "android", "app", "src", "main", "res", folder
        )
        os.makedirs(out_dir, exist_ok=True)
        draw_icon(size).save(os.path.join(out_dir, "ic_launcher.png"))


def feature_graphic(locale):
    img = gradient((1024, 500), TEAL_LIGHT, TEAL_DARK)
    d = ImageDraw.Draw(img, "RGBA")
    d.ellipse([-120, -140, 300, 280], fill=(255, 255, 255, 26))
    d.ellipse([760, 300, 1160, 700], fill=(255, 255, 255, 20))

    icon = draw_icon(320)
    mask = Image.new("L", (320, 320), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, 320, 320], radius=64, fill=255)
    if locale == "ar":
        img.paste(icon, (640, 90), mask)
        title = "تقسيم الفاتورة"
        lines = ["قسّم الفاتورة بعدل", "واعرف من يدفع لمن"]
        note = "يعمل دون اتصال - بلا إعلانات"
        d.text((600, 130), title, font=font(AR_BOLD, 76), fill=WHITE,
               anchor="ra", direction="rtl")
        y = 240
        for line in lines:
            d.text((600, y), line, font=font(AR_REG, 44),
                   fill=(220, 245, 238), anchor="ra", direction="rtl")
            y += 62
        d.text((600, 400), note, font=font(AR_BOLD, 34), fill=(255, 224, 160),
               anchor="ra", direction="rtl")
    else:
        img.paste(icon, (64, 90), mask)
        d.text((424, 118), "Bill Splitter", font=font(EN_BOLD, 72), fill=WHITE)
        d.text((428, 212), "Split fairly.", font=font(EN_REG, 46),
               fill=(220, 245, 238))
        d.text((428, 272), "See who pays whom.", font=font(EN_REG, 46),
               fill=(220, 245, 238))
        d.text((428, 368), "Offline • No ads • No account",
               font=font(EN_BOLD, 34), fill=(255, 224, 160))
    out = os.path.join(ROOT, "store", f"feature-{locale}.png")
    img.save(out)
    return out


if __name__ == "__main__":
    save_icon()
    print(feature_graphic("en"))
    print(feature_graphic("ar"))
    print("icon ok")
