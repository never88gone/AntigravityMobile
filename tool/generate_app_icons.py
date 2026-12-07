#!/usr/bin/env python3
"""从母版图生成糖葫芦重力（THL Antigravity）全平台 App 图标资源。"""
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
MASTER_SRC = ROOT / "assets" / "branding" / "app_icon_master.jpg"
BRANDING_PNG = ROOT / "assets" / "branding" / "app_icon_1024.png"


def make_squircle_mask(size: int, padding_ratio: float = 0.09, radius_ratio: float = 0.225) -> Image.Image:
    """生成带 macOS HIG 留白与圆角的抗锯齿 Alpha 遮罩。"""
    scale = 4
    hi = size * scale
    mask = Image.new("L", (hi, hi), 0)
    draw = ImageDraw.Draw(mask)
    pad = int(hi * padding_ratio)
    rect = [pad, pad, hi - pad - 1, hi - pad - 1]
    radius = int((hi - 2 * pad) * radius_ratio)
    draw.rounded_rectangle(rect, radius=radius, fill=255)
    return mask.resize((size, size), Image.Resampling.LANCZOS)


def generate_macos_icon(base: Image.Image, size: int) -> Image.Image:
    padding_ratio = 0.09
    inner_size = max(1, int(round(size * (1 - 2 * padding_ratio))))
    resized = base.resize((inner_size, inner_size), Image.Resampling.LANCZOS).convert("RGBA")
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    offset = (size - inner_size) // 2
    canvas.paste(resized, (offset, offset))
    mask = make_squircle_mask(size, padding_ratio=padding_ratio)
    canvas.putalpha(mask)
    return canvas


def main() -> None:
    if not MASTER_SRC.exists():
        raise SystemExit(f"找不到母版图标: {MASTER_SRC}")

    master = Image.open(MASTER_SRC).convert("RGB")
    master_1024 = master.resize((1024, 1024), Image.Resampling.LANCZOS)
    BRANDING_PNG.parent.mkdir(parents=True, exist_ok=True)
    master_1024.save(BRANDING_PNG, format="PNG", optimize=True)

    # 1. iOS AppIcon (无透明通道 RGB)
    ios_dir = ROOT / "ios" / "Runner" / "Assets.xcassets" / "AppIcon.appiconset"
    ios_sizes = {
        "Icon-App-20x20@1x.png": 20,
        "Icon-App-20x20@2x.png": 40,
        "Icon-App-20x20@3x.png": 60,
        "Icon-App-29x29@1x.png": 29,
        "Icon-App-29x29@2x.png": 58,
        "Icon-App-29x29@3x.png": 87,
        "Icon-App-40x40@1x.png": 40,
        "Icon-App-40x40@2x.png": 80,
        "Icon-App-40x40@3x.png": 120,
        "Icon-App-60x60@2x.png": 120,
        "Icon-App-60x60@3x.png": 180,
        "Icon-App-76x76@1x.png": 76,
        "Icon-App-76x76@2x.png": 152,
        "Icon-App-83.5x83.5@2x.png": 167,
        "Icon-App-1024x1024@1x.png": 1024,
    }
    for filename, px in ios_sizes.items():
        master_1024.resize((px, px), Image.Resampling.LANCZOS).save(ios_dir / filename, format="PNG")

    # 2. macOS AppIcon (HIG 圆角留白)
    macos_dir = ROOT / "macos" / "Runner" / "Assets.xcassets" / "AppIcon.appiconset"
    for px in [16, 32, 64, 128, 256, 512, 1024]:
        generate_macos_icon(master_1024, px).save(macos_dir / f"app_icon_{px}.png", format="PNG")

    # 3. Android mipmap 图标
    android_res = ROOT / "android" / "app" / "src" / "main" / "res"
    android_sizes = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }
    for folder, px in android_sizes.items():
        target = android_res / folder / "ic_launcher.png"
        target.parent.mkdir(parents=True, exist_ok=True)
        # Android 圆角图标更精致
        generate_macos_icon(master_1024, px).save(target, format="PNG")

    # 4. Windows app_icon.ico
    win_ico = ROOT / "windows" / "runner" / "resources" / "app_icon.ico"
    win_base = generate_macos_icon(master_1024, 256)
    win_base.save(
        win_ico,
        format="ICO",
        sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)],
    )
    print("所有多端 App 图标资源生成完成！")


if __name__ == "__main__":
    main()
