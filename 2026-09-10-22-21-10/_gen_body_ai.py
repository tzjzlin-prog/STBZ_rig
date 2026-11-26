"""
辅助骨生成器 - 人体示意图生成器（AI 底图版 v2）
改进: 标签分散到身体外侧 + 左右错开，避免重叠
"""
from PIL import Image, ImageDraw, ImageFont
import os, glob

BASE_DIR = r"C:/Users/Administrator/WorkBuddy/2026-09-10-22-21-10"
W, H = 360, 600
C_BG = (255, 255, 255)
C_MUSCLE = (60, 130, 230)
C_JIGGLE = (236, 100, 160)
C_HIGHLIGHT = (255, 200, 60)
C_LABEL_BG = (255, 255, 255, 235)
C_LABEL_BORDER = (80, 80, 80, 255)
C_TEXT = (40, 40, 40)
C_BACK = (140, 140, 140)
C_GREY = (180, 180, 180)

# (中文名, 英文键, [(x1,y1),(x2,y2)], 颜色键, 标签侧 'left'/'right')
CLASSES = [
    ("斜方",  "tr",  [(158, 130), (202, 130)], "muscle", "left"),
    ("锁骨",  "cl",  [(160, 148), (200, 148)], "muscle", "right"),
    ("肩垫",  "sp",  [(130, 155), (232, 155)], "muscle", "left"),
    ("肩胛",  "sc",  [(148, 178), (212, 178)], "back",   "right"),
    ("胸抖",  "ch",  [(156, 200), (204, 200)], "jiggle", "left"),
    ("肱二头", "bi",  [(140, 215), (220, 215)], "muscle", "right"),
    ("肘部",  "el",  [(108, 280), (252, 280)], "muscle", "left"),
    ("臀抖",  "hip", [(158, 330), (202, 330)], "jiggle", "right"),
    ("股四头", "qu",  [(160, 395), (200, 395)], "muscle", "left"),
    ("扭转",  "tw",  [(162, 450), (198, 450)], "muscle", "right"),
]

COLOR_MAP = {"muscle": C_MUSCLE, "jiggle": C_JIGGLE, "back": C_BACK}


def find_ai_image():
    pattern = os.path.join(BASE_DIR, "Anime_cel_shading_style_full_b_*.png")
    files = sorted(glob.glob(pattern), key=os.path.getmtime, reverse=True)
    return files[0] if files else None


def remove_watermark(img):
    w, h = img.size
    cw = min(280, w // 3)
    ch = min(90, h // 8)
    draw = ImageDraw.Draw(img)
    draw.rectangle([w - cw, h - ch, w, h], fill=(255, 255, 255))
    return img


def prepare_base():
    ai_path = find_ai_image()
    if not ai_path:
        raise FileNotFoundError("未找到 AI 生成的人体图")
    img = Image.open(ai_path).convert("RGB")
    img = remove_watermark(img)
    target_w = 360
    target_h = int(360 * img.size[1] / img.size[0])
    img = img.resize((target_w, target_h), Image.LANCZOS)
    canvas = Image.new("RGB", (W, H), C_BG)
    y_offset = (H - target_h) // 2
    canvas.paste(img, (0, y_offset))
    return canvas


def get_font(size):
    for p in [r"C:\Windows\Fonts\msyh.ttc", r"C:\Windows\Fonts\simhei.ttf", r"C:\Windows\Fonts\msyhbd.ttc"]:
        if os.path.exists(p):
            try:
                return ImageFont.truetype(p, size)
            except Exception:
                pass
    return ImageFont.load_default()


def draw_marker(draw, x, y, color, radius=6, highlight=False):
    if highlight:
        draw.ellipse([x - radius - 3, y - radius - 3, x + radius + 3, y + radius + 3],
                     fill=C_HIGHLIGHT, outline=(180, 120, 0), width=2)
        draw.ellipse([x - radius, y - radius, x + radius, y + radius],
                     fill=color, outline=(255, 255, 255), width=2)
    else:
        draw.ellipse([x - radius, y - radius, x + radius, y + radius],
                     fill=color, outline=(255, 255, 255), width=2)


def draw_label_outside(draw, point, text, font, highlight=False):
    """标签画在点的身体外侧，左点左侧、右点右侧"""
    px, py = point
    side = 'left' if px < W / 2 else 'right'
    bbox = draw.textbbox((0, 0), text, font=font)
    tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
    pad = 3
    if side == 'left':
        tx = px - 12 - tw
    else:
        tx = px + 12
    ty = py - th // 2
    bg_color = C_HIGHLIGHT if highlight else C_LABEL_BG
    border_color = (180, 120, 0) if highlight else C_LABEL_BORDER
    text_color = (120, 70, 0) if highlight else C_TEXT
    draw.rectangle([tx - pad, ty - pad, tx + tw + pad, ty + th + pad],
                   fill=bg_color, outline=border_color, width=1)
    draw.text((tx, ty), text, fill=text_color, font=font)


def draw_class(draw, font_label, cls_idx, highlight=False):
    name, key, points, color_key, label_side = CLASSES[cls_idx]
    color = COLOR_MAP[color_key]
    for px, py in points:
        draw_marker(draw, px, py, color, highlight=highlight)
    # 选 label_side 侧的锚点点画标签
    anchor = points[0] if label_side == 'left' else points[1]
    draw_label_outside(draw, anchor, name, font_label, highlight=highlight)


def draw_legend(draw, font_small):
    y = H - 22
    items = [("肌肉修型", C_MUSCLE), ("抖动", C_JIGGLE), ("背面", C_BACK)]
    x = 10
    for text, color in items:
        draw_marker(draw, x + 6, y, color, radius=5)
        draw.text((x + 16, y - 7), text, fill=C_TEXT, font=font_small)
        x += 85


def make_base(base_img):
    img = base_img.copy()
    overlay = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)
    font_label = get_font(13)
    font_small = get_font(11)
    for i in range(len(CLASSES)):
        draw_class(draw, font_label, i, highlight=False)
    draw_legend(draw, font_small)
    img.paste(overlay, (0, 0), overlay)
    return img


def make_highlight(base_img, cls_idx):
    img = base_img.copy()
    overlay = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)
    font_label = get_font(13)
    font_small = get_font(11)
    for i in range(len(CLASSES)):
        if i == cls_idx:
            continue
        name, key, points, color_key, label_side = CLASSES[i]
        for px, py in points:
            draw_marker(draw, px, py, C_GREY, highlight=False)
    draw_class(draw, font_label, cls_idx, highlight=True)
    draw_legend(draw, font_small)
    img.paste(overlay, (0, 0), overlay)
    return img


def main():
    print("=== 辅助骨生成器 - AI 底图 v2 ===")
    base = prepare_base()
    print(f"[OK] 底图准备完成: {base.size}")
    base_img = make_base(base)
    base_img.save(os.path.join(BASE_DIR, "aux_body.png"), "PNG", optimize=True)
    print(f"[OK] 底图已保存")
    for i in range(len(CLASSES)):
        hi = make_highlight(base, i)
        path = os.path.join(BASE_DIR, f"aux_body_{i+1}.png")
        hi.save(path, "PNG", optimize=True)
        print(f"[OK] 高亮 {i+1}: {CLASSES[i][0]}")


if __name__ == "__main__":
    main()