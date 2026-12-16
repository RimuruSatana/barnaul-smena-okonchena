"""Generate crisp Cyrillic signage and detail PNG textures for Barnaul buildings."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

OUT_DIR = Path(__file__).resolve().parent.parent / "assets" / "blender" / "textures"
FONT_BOLD = r"C:\Windows\Fonts\arialbd.ttf"
FONT_REG = r"C:\Windows\Fonts\arial.ttf"


def _load_font(path: str, size: int) -> ImageFont.FreeTypeFont:
    try:
        return ImageFont.truetype(path, size)
    except OSError:
        return ImageFont.load_default()


def _fit_text(draw: ImageDraw.ImageDraw, text: str, font_path: str, max_w: int, start_size: int) -> ImageFont.FreeTypeFont:
    size = start_size
    while size > 18:
        font = _load_font(font_path, size)
        bbox = draw.textbbox((0, 0), text, font=font)
        if (bbox[2] - bbox[0]) <= max_w:
            return font
        size -= 4
    return _load_font(font_path, 18)


def _draw_centered(draw: ImageDraw.ImageDraw, cx: int, cy: int, text: str, font: ImageFont.FreeTypeFont, fill, shadow=None):
    bbox = draw.textbbox((0, 0), text, font=font)
    tw = bbox[2] - bbox[0]
    th = bbox[3] - bbox[1]
    x = cx - tw // 2 - bbox[0]
    y = cy - th // 2 - bbox[1]
    if shadow is not None:
        draw.text((x + 3, y + 3), text, font=font, fill=shadow)
    draw.text((x, y), text, font=font, fill=fill)


def make_sign(
    filename: str,
    title: str,
    subtitle: str,
    bg_color: tuple,
    accent_color: tuple,
    title_color: tuple,
    sub_color: tuple,
    border_color: tuple,
    hazard_stripes: bool = False,
    wave_accent: bool = False,
    w: int = 1024,
    h: int = 256,
) -> None:
    img = Image.new("RGBA", (w, h), bg_color + (255,))
    draw = ImageDraw.Draw(img)

    # Top/bottom or side accent bars
    if hazard_stripes:
        stripe_w = 64
        for offset in range(-h, h * 2, 36):
            pts_l = [(0, offset), (stripe_w, offset - stripe_w), (stripe_w, offset - stripe_w + 18), (0, offset + 18)]
            draw.polygon(pts_l, fill=(25, 25, 28, 255))
            pts_r = [(w - stripe_w, offset), (w, offset - stripe_w), (w, offset - stripe_w + 18), (w - stripe_w, offset + 18)]
            draw.polygon(pts_r, fill=(25, 25, 28, 255))
        draw.rectangle([stripe_w, 0, stripe_w + 6, h], fill=(25, 25, 28, 255))
        draw.rectangle([w - stripe_w - 6, 0, w - stripe_w, h], fill=(25, 25, 28, 255))
    elif wave_accent:
        draw.rectangle([0, h - 52, w, h], fill=accent_color + (255,))
        draw.rectangle([0, h - 58, w, h - 52], fill=(245, 210, 90, 255))
    else:
        draw.rectangle([0, 0, w, 24], fill=accent_color + (255,))
        draw.rectangle([0, h - 24, w, h], fill=accent_color + (255,))

    # Outer metallic/painted frame
    draw.rectangle([6, 6, w - 7, h - 7], outline=border_color + (255,), width=6)

    max_tw = w - (170 if hazard_stripes else 90)
    f_title = _fit_text(draw, title, FONT_BOLD, max_tw, 118 if not subtitle else 98)
    title_y = h // 2 if not subtitle else int(h * 0.40)
    _draw_centered(draw, w // 2, title_y, title, f_title, title_color + (255,), shadow=(15, 15, 18, 190))

    if subtitle:
        f_sub = _fit_text(draw, subtitle, FONT_BOLD, max_tw, 38)
        sub_y = int(h * 0.76) if not wave_accent else int(h * 0.87)
        _draw_centered(draw, w // 2, sub_y, subtitle, f_sub, sub_color + (255,))

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    img.save(OUT_DIR / filename)


def make_clock_face(filename: str = "clock_face.png") -> None:
    import math
    size = 512
    img = Image.new("RGBA", (size, size), (24, 30, 42, 255))
    draw = ImageDraw.Draw(img)
    cx = cy = size // 2
    r = 236
    draw.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(238, 232, 214, 255), outline=(185, 148, 56, 255), width=14)
    draw.ellipse([cx - r + 24, cy - r + 24, cx + r - 24, cy + r - 24], outline=(40, 42, 48, 255), width=4)
    for i in range(12):
        ang = math.radians(i * 30 - 90)
        x1 = cx + math.cos(ang) * (r - 28)
        y1 = cy + math.sin(ang) * (r - 28)
        x2 = cx + math.cos(ang) * (r - 60)
        y2 = cy + math.sin(ang) * (r - 60)
        draw.line([(x1, y1), (x2, y2)], fill=(25, 25, 30, 255), width=10 if i % 3 == 0 else 6)
    # Hands set around 18:05 (end of factory shift!)
    draw.line([(cx, cy), (cx + 12, cy + 125)], fill=(25, 25, 30, 255), width=14)
    draw.line([(cx, cy), (cx + 95, cy - 135)], fill=(25, 25, 30, 255), width=9)
    draw.ellipse([cx - 14, cy - 14, cx + 14, cy + 14], fill=(185, 148, 56, 255))
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    img.save(OUT_DIR / filename)


def generate_all() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    make_sign(
        "sign_barnaulmash.png",
        "БАРНАУЛМАШ",
        "СТАНКОСТРОИТЕЛЬНЫЙ ЗАВОД",
        bg_color=(118, 26, 26),
        accent_color=(196, 154, 64),
        title_color=(245, 236, 212),
        sub_color=(235, 215, 165),
        border_color=(210, 175, 95),
    )
    make_sign(
        "sign_tsum.png",
        "ЦУМ",
        "ЦЕНТРАЛЬНЫЙ УНИВЕРМАГ",
        bg_color=(22, 62, 74),
        accent_color=(208, 168, 66),
        title_color=(250, 246, 232),
        sub_color=(240, 212, 130),
        border_color=(218, 178, 72),
    )
    make_sign(
        "sign_rechnoy.png",
        "РЕЧНОЙ ВОКЗАЛ",
        "ПОРТ БАРНАУЛ • РЕКА ОБЬ",
        bg_color=(22, 72, 126),
        accent_color=(16, 46, 86),
        title_color=(250, 252, 255),
        sub_color=(235, 220, 150),
        border_color=(225, 235, 248),
        wave_accent=True,
    )
    make_sign(
        "sign_sto.png",
        "СТО НА КОЛЕНКЕ",
        "СЕРВИС • ТЮНИНГ • ПОКРАСКА",
        bg_color=(242, 186, 24),
        accent_color=(28, 28, 32),
        title_color=(20, 20, 24),
        sub_color=(32, 32, 36),
        border_color=(25, 25, 28),
        hazard_stripes=True,
    )
    make_sign(
        "sign_maria.png",
        "МАРИЯ-ДВА",
        "ПРОДУКТЫ • 24 ЧАСА",
        bg_color=(186, 28, 36),
        accent_color=(30, 128, 58),
        title_color=(255, 255, 255),
        sub_color=(255, 240, 190),
        border_color=(250, 250, 250),
    )
    make_sign(
        "sign_seven.png",
        "СЕМЁРОЧКА",
        "УНИВЕРСАМ У ДОМА",
        bg_color=(26, 118, 52),
        accent_color=(205, 36, 36),
        title_color=(255, 255, 255),
        sub_color=(248, 244, 210),
        border_color=(245, 245, 245),
    )
    make_sign(
        "sign_lenta.png",
        "ЛЕНТА-ВЕРЁВКА",
        "ГИПЕРМАРКЕТ НИЗКИХ ЦЕН",
        bg_color=(16, 58, 136),
        accent_color=(246, 196, 24),
        title_color=(255, 218, 45),
        sub_color=(255, 255, 255),
        border_color=(246, 196, 24),
    )
    make_sign(
        "sign_yarche.png",
        "ЯРЧЕ-ТЁМНЕЕ",
        "ПРОДУКТЫ • НАПИТКИ",
        bg_color=(42, 152, 46),
        accent_color=(250, 218, 30),
        title_color=(255, 255, 255),
        sub_color=(255, 252, 200),
        border_color=(250, 218, 30),
    )
    make_sign(
        "sign_grilnitsa.png",
        "ГРИЛЬНИЦА №0",
        "ШАУРМА • КОФЕ • ГРИЛЬ",
        bg_color=(26, 26, 30),
        accent_color=(242, 98, 22),
        title_color=(255, 148, 48),
        sub_color=(245, 245, 245),
        border_color=(242, 98, 22),
    )
    make_sign(
        "sign_garage_14.png",
        "ГСК ПОТОК • №14",
        "",
        bg_color=(48, 68, 92),
        accent_color=(210, 215, 220),
        title_color=(245, 248, 252),
        sub_color=(245, 248, 252),
        border_color=(205, 210, 215),
        w=512,
        h=192,
    )
    make_sign(
        "sign_police.png",
        "ПОЛИЦИЯ • ДПС",
        "ДЕЖУРНАЯ ЧАСТЬ • 102",
        bg_color=(14, 42, 108),
        accent_color=(36, 152, 226),
        title_color=(255, 255, 255),
        sub_color=(246, 214, 96),
        border_color=(232, 192, 68),
        w=1024,
        h=256,
    )
    make_sign(
        "sign_hospital.png",
        "БОЛЬНИЦА №1",
        "СКОРАЯ ПОМОЩЬ • ПРИЁМНЫЙ ПОКОЙ",
        bg_color=(242, 245, 248),
        accent_color=(196, 28, 32),
        title_color=(188, 22, 26),
        sub_color=(36, 46, 62),
        border_color=(196, 28, 32),
        w=1024,
        h=256,
    )
    make_clock_face("clock_face.png")
    print(f"Generated {len(list(OUT_DIR.glob('*.png')))} textures in {OUT_DIR}")


if __name__ == "__main__":
    generate_all()
