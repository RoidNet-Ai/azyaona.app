#!/usr/bin/env python3
"""Frame raw emulator captures into Play phone screenshots (1080x1920)."""
import os

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEAL = (14, 124, 102)
TEAL_DARK = (9, 92, 76)
TEAL_LIGHT = (20, 160, 133)
WHITE = (255, 255, 255)
CREAM = (255, 224, 160)

EN_BOLD = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
AR_BOLD = "/usr/share/fonts/truetype/noto/NotoSansArabic-Bold.ttf"

HEADLINES = {
    "en-US": [
        "Add the people",
        "Anyone can join",
        "Add every item",
        "Who paid? Who shared?",
        "See every share",
        "Who pays whom",
        "English and Arabic",
        "Edit or delete anytime",
    ],
    "ar": [
        "أضف الأشخاص",
        "أي شخص يمكنه المشاركة",
        "أضف كل بند",
        "من دفع؟ ومن شارك؟",
        "اعرف حصة كل شخص",
        "من يدفع لمن",
        "عربي وإنجليزي",
        "عدّل أو احذف في أي وقت",
    ],
}


def gradient(size, top, bottom):
    img = Image.new("RGB", size, top)
    draw = ImageDraw.Draw(img)
    for y in range(size[1]):
        t = y / max(size[1] - 1, 1)
        color = tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3))
        draw.line([(0, y), (size[0], y)], fill=color)
    return img


def compose(locale, index, headline):
    raw_path = os.path.join(
        ROOT, "store", "screenshots-raw", locale, f"{index:02d}.png"
    )
    raw = Image.open(raw_path).convert("RGB")
    canvas = gradient((1080, 1920), TEAL_LIGHT, TEAL_DARK)
    draw = ImageDraw.Draw(canvas, "RGBA")
    draw.ellipse([-160, -180, 340, 320], fill=(255, 255, 255, 26))
    draw.ellipse([820, 1560, 1240, 1980], fill=(255, 255, 255, 20))

    is_ar = locale == "ar"
    font_path = AR_BOLD if is_ar and os.path.exists(AR_BOLD) else EN_BOLD
    size = 72
    while size > 40:
        font = ImageFont.truetype(font_path, size)
        bbox = draw.textbbox((0, 0), headline, font=font)
        if bbox[2] - bbox[0] <= 960:
            break
        size -= 4
    draw.text(
        (540, 118),
        headline,
        font=font,
        fill=WHITE,
        anchor="mm",
        direction="rtl" if is_ar else "ltr",
    )
    draw.rounded_rectangle([490, 176, 590, 190], radius=7, fill=CREAM)

    # Phone shot: width 880, top at 230, rounded corners, white border.
    shot_w = 880
    shot_h = int(raw.height * shot_w / raw.width)
    shot = raw.resize((shot_w, shot_h), Image.LANCZOS)
    x = (1080 - shot_w) // 2
    y = 230
    border = Image.new("RGB", (shot_w + 16, shot_h + 16), WHITE)
    mask = Image.new("L", border.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        [0, 0, border.width, border.height], radius=44, fill=255
    )
    canvas.paste(border, (x - 8, y - 8), mask)
    shot_mask = Image.new("L", shot.size, 0)
    ImageDraw.Draw(shot_mask).rounded_rectangle(
        [0, 0, shot.width, shot.height], radius=38, fill=255
    )
    canvas.paste(shot, (x, y), shot_mask)

    out_dir = os.path.join(ROOT, "store", "screenshots", locale)
    os.makedirs(out_dir, exist_ok=True)
    out = os.path.join(out_dir, f"{index:02d}.png")
    canvas.save(out)
    print("COMPOSED", out, canvas.size, os.path.getsize(out))
    return out


def main():
    for locale, headlines in HEADLINES.items():
        for index, headline in enumerate(headlines, start=1):
            compose(locale, index, headline)
    print("COMPOSE_OK 16 screenshots")


if __name__ == "__main__":
    main()
