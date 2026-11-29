#!/usr/bin/env python3
"""
Passwordless Live SDDM Wallpaper & Material You Palette Sync.
Writes to /var/cache/arushell-sddm/ (created once by install_sddm_theme.sh,
owned by current user with 0755 dir / 0644 files and symlinked into SDDM theme).
"""

import colorsys
import json
import os
import shutil
import subprocess
import sys

CACHE_DIR = "/var/cache/arushell-sddm"
BG_OUT = os.path.join(CACHE_DIR, "background.jpg")
CONF_OUT = os.path.join(CACHE_DIR, "theme.conf")
SETTINGS_JSON = os.path.expanduser("~/.config/quickshell/AruShell/settings.json")
SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
EXTRACTOR = os.path.join(SCRIPT_DIR, "extract_color.py")


def hsla_hex(h: float, s: float, l: float) -> str:
    r, g, b = colorsys.hls_to_rgb(h % 1.0, max(0.0, min(1.0, l)), max(0.0, min(1.0, s)))
    return f"#{int(r * 255):02x}{int(g * 255):02x}{int(b * 255):02x}"


def main() -> int:
    if not os.path.isdir(CACHE_DIR) or not os.access(CACHE_DIR, os.W_OK):
        return 0

    try:
        cfg = json.load(open(SETTINGS_JSON, encoding="utf-8"))
    except Exception:
        cfg = {}

    wp = (sys.argv[1] if len(sys.argv) > 1 else str(cfg.get("wallpaperPath") or "")).strip()
    seed_hex = (sys.argv[2] if len(sys.argv) > 2 else str(cfg.get("accentOverride") or "")).strip()
    font_fam = str(cfg.get("fontFamily") or "Google Sans").strip()

    if wp and os.path.isfile(wp):
        tmp_bg = BG_OUT + ".tmp"
        ext = os.path.splitext(wp)[1].lower()
        converted = False
        if ext in (".mp4", ".webm", ".mkv"):
            for ss in ("1", "0"):
                try:
                    subprocess.run(
                        ["ffmpeg", "-y", "-loglevel", "error", "-ss", ss, "-i", wp, "-vframes", "1", "-q:v", "2", "-f", "mjpeg", tmp_bg],
                        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=8, check=False
                    )
                    if os.path.isfile(tmp_bg) and os.path.getsize(tmp_bg) > 1000:
                        converted = True
                        break
                except Exception:
                    continue
        if not converted:
            try:
                from PIL import Image
                with Image.open(wp) as im:
                    im.convert("RGB").save(tmp_bg, format="JPEG", quality=92, optimize=True)
                converted = True
            except Exception:
                converted = False
        if not converted and ext not in (".mp4", ".webm", ".mkv"):
            shutil.copy2(wp, tmp_bg)
            converted = True
        if converted and os.path.isfile(tmp_bg):
            os.chmod(tmp_bg, 0o644)
            os.replace(tmp_bg, BG_OUT)

        if not seed_hex and os.path.isfile(EXTRACTOR):
            try:
                seed_hex = subprocess.check_output(["python3", EXTRACTOR, wp], text=True, timeout=6).strip()
            except Exception:
                seed_hex = ""

    h, s = 0.72, 0.50
    if seed_hex.startswith("#") and len(seed_hex) == 7:
        try:
            r = int(seed_hex[1:3], 16) / 255.0
            g = int(seed_hex[3:5], 16) / 255.0
            b = int(seed_hex[5:7], 16) / 255.0
            hh, _ll, ss = colorsys.rgb_to_hls(r, g, b)
            h = hh
            s = max(0.28, min(0.85, ss))
        except Exception:
            pass

    accent = hsla_hex(h, min(0.76, s + 0.12), 0.78)
    on_accent = hsla_hex(h, min(0.55, s), 0.15)
    pcont = hsla_hex(h, min(0.52, s * 0.85), 0.27)
    on_pcont = hsla_hex(h, min(0.65, s), 0.91)
    surf = hsla_hex(h, min(0.28, s * 0.45), 0.12)
    surf_h = hsla_hex(h, min(0.30, s * 0.48), 0.18)
    on_surf = hsla_hex(h, 0.10, 0.94)
    on_svar = hsla_hex(h, 0.12, 0.74)
    outline = hsla_hex(h, 0.16, 0.34)

    conf = f"""[General]
FontFamily={font_fam}
Background=background.jpg
AccentColor={accent}
OnAccentColor={on_accent}
PrimaryContainerColor={pcont}
OnPrimaryContainerColor={on_pcont}
SurfaceColor={surf}
SurfaceHighColor={surf_h}
OnSurfaceColor={on_surf}
OnSurfaceVariantColor={on_svar}
OutlineColor={outline}
"""
    tmp_conf = CONF_OUT + ".tmp"
    with open(tmp_conf, "w", encoding="utf-8") as f:
        f.write(conf)
    os.chmod(tmp_conf, 0o644)
    os.replace(tmp_conf, CONF_OUT)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
