#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC_THEME="${SCRIPT_DIR}/sddm-theme/arushell-material-you"
DST_THEME="/usr/share/sddm/themes/arushell-material-you"
CACHE_DIR="/var/cache/arushell-sddm"

echo "==> Установка темы SDDM 'AruShell Material You' с автосинхронизацией обоев..."
sudo mkdir -p /usr/share/sddm/themes /etc/sddm.conf.d "${CACHE_DIR}"
sudo rm -rf "${DST_THEME}"
sudo cp -r "${SRC_THEME}" "${DST_THEME}"

# Writable user-owned bridge for passwordless live wallpaper & palette sync from AruShell
sudo chown -R "${USER}:${USER}" "${CACHE_DIR}"
sudo chmod 755 "${CACHE_DIR}"

# Sync Bebas Neue font for Caelestia-style clock
if [ -f "${SCRIPT_DIR}/assets/fonts/BebasNeue-Regular.ttf" ]; then
    sudo cp "${SCRIPT_DIR}/assets/fonts/BebasNeue-Regular.ttf" "${DST_THEME}/BebasNeue-Regular.ttf"
fi

# Sync user's ~/.face avatar if present
if [ -f "${HOME}/.face" ]; then
    sudo cp "${HOME}/.face" "${DST_THEME}/avatar.png"
    sudo chmod 644 "${DST_THEME}/avatar.png"
    echo "  [OK] Скопирован аватар из ~/.face"
fi

# Populate initial wallpaper & Material You palette into /var/cache/arushell-sddm
PY_BIN="${HOME}/.config/quickshell/AruShell/.venv/bin/python3"
if [ -x "${PY_BIN}" ]; then
    "${PY_BIN}" "${SCRIPT_DIR}/services/sddm_sync.py" || python3 "${SCRIPT_DIR}/services/sddm_sync.py" || true
else
    python3 "${SCRIPT_DIR}/services/sddm_sync.py" || true
fi

# Symlink theme's background.jpg and theme.conf to /var/cache/arushell-sddm so AruShell updates SDDM automatically
sudo rm -f "${DST_THEME}/background.jpg" "${DST_THEME}/background.png" "${DST_THEME}/background.webp" "${DST_THEME}/theme.conf"
sudo ln -sf "${CACHE_DIR}/background.jpg" "${DST_THEME}/background.jpg"
sudo ln -sf "${CACHE_DIR}/theme.conf" "${DST_THEME}/theme.conf"
echo "  [OK] Настроена автоматическая синхронизация обоев и палитры SDDM (${CACHE_DIR})"

sudo tee /etc/sddm.conf.d/zz-arushell.conf >/dev/null <<'SDDMEOF'
[Theme]
Current=arushell-material-you
SDDMEOF

echo "Готово! Теперь любые обои, выбранные в карусели AruShell (Super+W), автоматически синхронизируются с SDDM."
echo "Проверить превью без перезагрузки:"
echo "  sddm-greeter-qt6 --test-mode --theme ${DST_THEME}"
