#!/usr/bin/env python3
"""
AruShell Wallpaper Scanner with Video (.mp4/.webm/.mkv) & GIF support.
Generates fast cached JPEG thumbnails via ffmpeg for video wallpapers so the
3D carousel and Material You color extractor stay instant and 120 FPS smooth.
"""

import hashlib
import json
import os
import shutil
import subprocess
import sys

IMG_EXTS = {".jpg", ".jpeg", ".png", ".webp"}
GIF_EXTS = {".gif"}
VID_EXTS = {".mp4", ".webm", ".mkv"}
ALL_EXTS = IMG_EXTS | GIF_EXTS | VID_EXTS

THUMB_DIR = os.path.expanduser("~/.cache/arushell/wall_thumbs")
HAS_FFMPEG = shutil.which("ffmpeg") is not None


def ensure_video_thumb(video_path: str) -> str:
    if not HAS_FFMPEG:
        return ""
    os.makedirs(THUMB_DIR, exist_ok=True)
    try:
        st = os.stat(video_path)
        key = f"{video_path}:{st.st_size}:{int(st.st_mtime)}"
    except Exception:
        key = video_path
    h = hashlib.md5(key.encode("utf-8")).hexdigest()
    thumb = os.path.join(THUMB_DIR, f"{h}.jpg")
    if os.path.isfile(thumb) and os.path.getsize(thumb) > 500:
        return thumb

    for ss in ("1", "0"):
        try:
            subprocess.run(
                [
                    "ffmpeg", "-y", "-loglevel", "error",
                    "-ss", ss, "-i", video_path,
                    "-vframes", "1", "-vf", "scale=720:-1", "-q:v", "4",
                    thumb,
                ],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=6,
                check=False,
            )
            if os.path.isfile(thumb) and os.path.getsize(thumb) > 500:
                return thumb
        except Exception:
            continue
    return ""


def main() -> int:
    try:
        custom = json.loads(sys.argv[1]) if len(sys.argv) > 1 else []
    except Exception:
        custom = []

    defaults = [
        "~/Pictures/Wallpapers",
        "~/Wallpapers",
        "~/Изображения/Wallpapers",
        "~/.local/share/wallpapers",
        "~/.config/hypr/wallpapers",
        "/usr/share/backgrounds",
    ]
    dirs = custom if len(custom) > 0 else defaults
    seen = set()
    out = []

    for d in dirs:
        dp = os.path.expanduser(str(d))
        if not os.path.isdir(dp):
            continue
        for cur_root, _, files in os.walk(dp):
            rl = cur_root.lower()
            if "screenshots" in rl or "снимки экрана" in rl or ".thumbs" in rl:
                continue
            for fn in sorted(files):
                ext = os.path.splitext(fn)[1].lower()
                if ext not in ALL_EXTS:
                    continue
                fp = os.path.join(cur_root, fn)
                if fp in seen:
                    continue
                try:
                    if os.path.getsize(fp) < 25000:
                        continue
                except Exception:
                    continue
                seen.add(fp)
                if ext in VID_EXTS:
                    thumb = ensure_video_thumb(fp)
                    if not thumb:
                        continue
                    mtype = "video"
                elif ext in GIF_EXTS:
                    thumb = fp
                    mtype = "gif"
                else:
                    thumb = fp
                    mtype = "image"

                out.append({
                    "path": fp,
                    "thumb": thumb,
                    "name": os.path.splitext(fn)[0],
                    "folder": os.path.basename(cur_root),
                    "mediaType": mtype,
                })
                if len(out) >= 180:
                    break
            if len(out) >= 180:
                break

    print(json.dumps(out, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
