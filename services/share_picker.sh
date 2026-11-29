#!/usr/bin/env bash
set -euo pipefail

# Native AruShell Material You Screen-Share Picker for xdg-desktop-portal-hyprland
# Conforms 100% to hyprland-share-picker stdout protocol:
#   [SELECTION]/screen:<output>
#   [SELECTION]/window:<handle>
#   [SELECTION]/region:<output>@<x>,<y>,<w>,<h>

# Fallback to stock hyprland-share-picker if AruShell isn't running
if ! pgrep -x quickshell >/dev/null 2>&1; then
    exec hyprland-share-picker "$@"
fi

REQ_JSON="/tmp/arushell_share_req_$$.json"
RES_TXT="/tmp/arushell_share_res_$$.txt"
rm -f "${REQ_JSON}" "${RES_TXT}"
trap 'rm -f "${REQ_JSON}" "${RES_TXT}"' EXIT

python3 - "${REQ_JSON}" <<'PYEOF'
import json, os, subprocess, sys

req_path = sys.argv[1]
raw_win = os.environ.get("XDPH_WINDOW_SHARING_LIST", "")
windows = []
if raw_win:
    for entry in raw_win.split("[HE>]"):
        if not entry.strip():
            continue
        parts_hc = entry.split("[HC>]", 1)
        if len(parts_hc) != 2:
            continue
        wid = parts_hc[0].strip()
        parts_ht = parts_hc[1].split("[HT>]", 1)
        wclass = parts_ht[0].strip()
        wtitle = parts_ht[1].strip() if len(parts_ht) == 2 else wclass
        if wid:
            windows.append({"id": wid, "cls": wclass, "title": wtitle or wclass})

monitors = []
try:
    out = subprocess.check_output(["hyprctl", "monitors", "-j"], text=True, timeout=2)
    for m in json.loads(out):
        monitors.append({
            "name": m.get("name", ""),
            "desc": m.get("description", "") or m.get("name", ""),
            "width": m.get("width", 0),
            "height": m.get("height", 0),
            "x": m.get("x", 0),
            "y": m.get("y", 0),
            "refresh": round(float(m.get("refreshRate", 60))),
        })
except Exception:
    pass

with open(req_path, "w", encoding="utf-8") as f:
    json.dump({"monitors": monitors, "windows": windows}, f, ensure_ascii=False)
PYEOF

if ! quickshell ipc -c AruShell call sharepicker open "${REQ_JSON}" "${RES_TXT}" >/dev/null 2>&1; then
    exec hyprland-share-picker "$@"
fi

# Wait up to 120 seconds for user selection
for _ in $(seq 1 2400); do
    if [ -f "${RES_TXT}" ]; then
        SEL="$(cat "${RES_TXT}" 2>/dev/null || true)"
        if [ -z "${SEL}" ] || [ "${SEL}" = "CANCEL" ]; then
            exit 1
        fi
        printf "%s\n" "${SEL}"
        exit 0
    fi
    sleep 0.05
done

exit 1
