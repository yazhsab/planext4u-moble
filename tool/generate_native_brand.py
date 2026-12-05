"""Generate native launcher and splash assets from the bundled OFL brand font.

Run with Python 3 and Pillow. No downloaded fonts, raster source artwork, app
permissions, or network services are used. Commit generated native resources.
"""

import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


ROOT = Path(__file__).resolve().parent.parent
FONT = ROOT / "packages/design_system/assets/fonts/plus_jakarta_sans/PlusJakartaSans-wght.ttf"
ROLES = {
    "customer": ("#007A7A", "#FFFFFF"),
    "vendor": ("#011D33", "#FFFFFF"),
    "rider": ("#F89F03", "#011D33"),
}
DENSITIES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}


def mark(foreground, background=None, font_size=400):
    image = Image.new("RGBA", (1024, 1024), background or (0, 0, 0, 0))
    font = ImageFont.truetype(str(FONT), font_size)
    font.set_variation_by_axes([800])
    draw = ImageDraw.Draw(image)
    left, top, right, bottom = draw.textbbox((0, 0), "p4u", font=font)
    draw.text(((1024 - right + left) / 2 - left,
               (1024 - bottom + top) / 2 - top), "p4u", font=font, fill=foreground)
    return image


def save(image, path, size, opaque=False):
    path.parent.mkdir(parents=True, exist_ok=True)
    output = image.resize((size, size), Image.Resampling.LANCZOS)
    if opaque:
        output = output.convert("RGB")
    output.save(path, optimize=True)


def android_styles():
    return """<?xml version="1.0" encoding="utf-8"?>
<resources>
    <style name="LaunchTheme" parent="@android:style/Theme.Light.NoTitleBar">
        <item name="android:windowBackground">@drawable/launch_background</item>
        <item name="android:windowSplashScreenBackground">@color/brand_launch_background</item>
        <item name="android:windowSplashScreenAnimatedIcon">@drawable/brand_splash_masked</item>
    </style>
</resources>
"""


for role, (background, foreground) in ROLES.items():
    icon = mark(foreground, background)
    adaptive = mark(foreground, font_size=340)
    ios = ROOT / "apps" / role / "ios/Runner/Assets.xcassets"
    icons = ios / "AppIcon.appiconset"
    for entry in json.loads((icons / "Contents.json").read_text())["images"]:
        if "filename" in entry:
            size = round(float(entry["size"].split("x")[0]) * float(entry["scale"].removesuffix("x")))
            save(icon, icons / entry["filename"], size, opaque=True)
    launch = mark("#007A7A")
    for scale in (1, 2, 3):
        suffix = "" if scale == 1 else f"@{scale}x"
        save(launch, ios / f"LaunchImage.imageset/LaunchImage{suffix}.png", 168 * scale)
    storyboard = ROOT / "apps" / role / "ios/Runner/Base.lproj/LaunchScreen.storyboard"
    storyboard.write_text(storyboard.read_text().replace('width="168" height="185"', 'width="168" height="168"'))

    res = ROOT / "apps" / role / "android/app/src/main/res"
    for density, scale in DENSITIES.items():
        save(icon, res / f"mipmap-{density}/ic_launcher.png", round(48 * scale), opaque=True)
        save(adaptive, res / f"mipmap-{density}/ic_launcher_foreground.png", round(108 * scale))
        save(launch, res / f"drawable-{density}/brand_splash.png", round(168 * scale))
        save(mark("#FFFFFF"), res / f"drawable-night-{density}/brand_splash.png", round(168 * scale))
    for qualifier in ("drawable", "drawable-v21"):
        (res / qualifier / "launch_background.xml").write_text("""<?xml version="1.0" encoding="utf-8"?>
<layer-list xmlns:android="http://schemas.android.com/apk/res/android">
    <item android:drawable="@color/brand_launch_background" />
    <item><bitmap android:gravity="center" android:src="@drawable/brand_splash" /></item>
</layer-list>
""")
    for qualifier, launch_background in (("values", "#FFFFFF"), ("values-night", "#011D33")):
        (res / qualifier / "brand_colors.xml").write_text(f"""<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="brand_icon_background">{background}</color>
    <color name="brand_launch_background">{launch_background}</color>
</resources>
""")
    adaptive_dir = res / "mipmap-anydpi-v26"
    adaptive_dir.mkdir(exist_ok=True)
    (adaptive_dir / "ic_launcher.xml").write_text("""<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/brand_icon_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
</adaptive-icon>
""")
    # Keep the wordmark inside the Android 12+ circular splash mask.
    (res / "drawable" / "brand_splash_masked.xml").write_text("""<?xml version="1.0" encoding="utf-8"?>
<inset xmlns:android="http://schemas.android.com/apk/res/android"
    android:drawable="@drawable/brand_splash"
    android:inset="16%" />
""")
    for qualifier in ("values-v31", "values-night-v31"):
        directory = res / qualifier
        directory.mkdir(exist_ok=True)
        (directory / "styles.xml").write_text(android_styles())
    print(f"Generated {role} native icons and launch assets")
