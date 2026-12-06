"""把 Android 的启动图标合成成 Windows 用的 .ico。

Android 那边是自适应图标（背景 432 + 前景 432），旧版 `ic_launcher.png` 是同一套
素材压出来的 192px 成品；Windows 需要多尺寸 ico（16–256），直接放大 192 会糊，
所以这里按自适应图标的规则（前景按安全区缩放）重新合成 432 画布再导出。

用法：
  python tool/make_windows_icon.py
输出：
  windows/runner/resources/app_icon.ico      （多尺寸，exe / 窗口 / 任务栏）
  build/icon/app_icon_1024.png               （给 MSIX 之类的打包工具用）
"""

from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
RES = ROOT / "android" / "app" / "src" / "main" / "res" / "mipmap-xxxhdpi"
BG = RES / "ic_launcher_background.png"
FG = RES / "ic_launcher_foreground.png"

ICO_OUT = ROOT / "windows" / "runner" / "resources" / "app_icon.ico"
PNG_OUT = ROOT / "build" / "icon" / "app_icon_1024.png"

# 自适应图标规范：前景画布 108dp，安全区只有中间 72dp（2/3）。
ADAPTIVE_CONTENT_RATIO = 1 / 1.5

# 老版图标是圆角方形，圆角半径约占边长 22%。
CORNER_RADIUS_RATIO = 0.22

# Windows 任务栏 / 资源管理器会用这些尺寸，256 用于大图标视图。
ICO_SIZES = (16, 20, 24, 32, 40, 48, 64, 96, 128, 256)


def compose(canvas: int = 432) -> Image.Image:
    background = Image.open(BG).convert("RGB").resize((canvas, canvas), Image.LANCZOS)
    foreground = Image.open(FG).convert("RGBA").resize((canvas, canvas), Image.LANCZOS)

    image = Image.new("RGBA", (canvas, canvas), (0, 0, 0, 0))
    image.paste(background, (0, 0))
    image.alpha_composite(foreground)

    # 自适应图标的前景是全画布 108dp、内容只占中间 72dp；成品图标按「内容铺满」
    # 来裁，才和 Android 桌面上看到的一致。
    keep = int(canvas * ADAPTIVE_CONTENT_RATIO)
    offset = (canvas - keep) // 2
    image = image.crop((offset, offset, offset + keep, offset + keep))
    image = image.resize((canvas, canvas), Image.LANCZOS)

    mask = Image.new("L", (canvas, canvas), 0)
    draw = ImageDraw.Draw(mask)
    radius = int(canvas * CORNER_RADIUS_RATIO)
    draw.rounded_rectangle((0, 0, canvas - 1, canvas - 1), radius=radius, fill=255)
    image.putalpha(mask)
    return image


def main() -> None:
    icon = compose()

    ICO_OUT.parent.mkdir(parents=True, exist_ok=True)
    icon.save(ICO_OUT, format="ICO", sizes=[(s, s) for s in ICO_SIZES])
    print(f"wrote {ICO_OUT.relative_to(ROOT)} ({ICO_OUT.stat().st_size} bytes, "
          f"sizes={ICO_SIZES})")

    PNG_OUT.parent.mkdir(parents=True, exist_ok=True)
    icon.resize((1024, 1024), Image.LANCZOS).save(PNG_OUT)
    print(f"wrote {PNG_OUT.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
