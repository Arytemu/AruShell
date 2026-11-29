#!/usr/bin/env bash
set -euo pipefail

# Universal GitHub publisher & release formatter for Arytemu/AruShell
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_SLUG="Arytemu/AruShell"
RELEASE_TAG="${1:-v1.3.5}"
TMP_REPO="/tmp/AruShell-gh-publish"

echo "==> Публикация и оформление ${REPO_SLUG} (${RELEASE_TAG})..."

if ! command -v gh >/dev/null 2>&1; then
    echo "[!] Установите GitHub CLI: sudo pacman -S github-cli && gh auth login"
    exit 1
fi

gh auth setup-git >/dev/null 2>&1 || true

rm -rf "${TMP_REPO}"
if gh repo view "${REPO_SLUG}" >/dev/null 2>&1; then
    git clone "https://github.com/${REPO_SLUG}.git" "${TMP_REPO}"
else
    mkdir -p "${TMP_REPO}"
    git -C "${TMP_REPO}" init -b main
fi

# Sync fresh files into repo (preserving .git, skipping .venv and caches)
find "${TMP_REPO}" -mindepth 1 -maxdepth 1 ! -name '.git' -exec rm -rf {} +
cp -r "${SCRIPT_DIR}/." "${TMP_REPO}/"
rm -rf "${TMP_REPO}/.git.bak" "${TMP_REPO}/.venv" "${TMP_REPO}/__pycache__" "${TMP_REPO}/services/__pycache__"

cd "${TMP_REPO}"
git add -A
if ! git diff --cached --quiet; then
    git commit -m "Release ${RELEASE_TAG}: 3D skewed wallpaper carousel (video/GIF), Material You Share Picker, screen recording & power selector"
fi

if ! git remote get-url origin >/dev/null 2>&1; then
    gh repo create AruShell --public --source=. --remote=origin --push
else
    git push -u origin main
fi

echo "==> Обновляю Description и Topics репозитория..."
gh repo edit "${REPO_SLUG}" \
    --description "Material 3 Expressive Desktop Shell built with Quickshell (Qt6 QML) for Hyprland — 3D skewed wallpaper carousel (images/GIF/video + SDDM sync), Material You Share Picker with live previews, 4-column drag & resize QuickSettings, screen recorder, Cava visualizer, 4-tab Dynamic Island & Caelestia lock screen" \
    --add-topic quickshell \
    --add-topic hyprland \
    --add-topic material-you \
    --add-topic material-3 \
    --add-topic wayland \
    --add-topic qml \
    --add-topic qt6 \
    --add-topic linux-ricing \
    --add-topic dotfiles \
    --add-topic desktop-shell

ZIP_ASSET="/tmp/AruShell-${RELEASE_TAG}.zip"
rm -f "${ZIP_ASSET}"
(cd "$(dirname "${SCRIPT_DIR}")" && zip -qr "${ZIP_ASSET}" "$(basename "${SCRIPT_DIR}")" -x "*/.git/*" "*/.venv/*" "*/__pycache__/*" "*.pyc") || true

NOTES="## Что нового в AruShell ${RELEASE_TAG}
- **Полноэкранная 3D-карусель обоев (\`Super + W\`) с поддержкой видео и GIF**: скошенные параллелограммы с неискажённым изображением внутри, живое расширение новых обоев поверх старых, прокрутка колёсиком и клавиатурой, поиск \`Ctrl+F\`, поддержка \`.mp4/.webm/.mkv/.gif\` с авто-превью через \`ffmpeg\`, автопауза под окнами и управление папками в Настройках.
- **Нативный Material You Share Picker (\`xdph.conf\`)**: заменяет стандартное окно \`hyprland-share-picker\` на оверлей в стиле AruShell с живым превью мониторов и открытых окон (\`ScreencopyView\`) + выделением области (\`slurp\`).
- **Запись экрана и области**: плитка «Запись» в QuickSettings (весь экран / область + звук системы через \`wf-recorder\` / \`wl-screenrec\`), пульсирующий таймер и остановка в один клик прямо в \`DynamicIsland\`.
- **Новое меню режимов питания**: клик по плитке «Питание» открывает 3 карточки — **Эко**, **Баланс** и **Производительность**.
- **Автосинхронизация SDDM без пароля**: выбранные обои (включая видео-кадры) и палитра Material You автоматически обновляются в теме SDDM (\`/var/cache/arushell-sddm\`).
- **Надёжная погода на Open-Meteo + выбор города**: резервный \`wttr.in\`, кэш, автоповтор на старте и поле «Город для погоды» в настройках.
- **Оптимизация и полировка**: GPU \`Scale\`/\`Translate\` анимации, точная зона наведения дока по центру, фиксированные слоты шрифтов в \`AlbumCard\`, раскладконезависимый бинд скриншота \`Super+Shift+code:39\` и полная очистка легаси-кода.

### Установка и обновление
- Первая установка: \`./install.sh\`
- Быстрое обновление (сохраняет настройки): \`./update.sh\`
- Подключить автосинхронизацию SDDM (1 раз): \`./install_sddm_theme.sh\`"

echo "==> Публикую релиз ${RELEASE_TAG}..."
if gh release view "${RELEASE_TAG}" --repo "${REPO_SLUG}" >/dev/null 2>&1; then
    gh release edit "${RELEASE_TAG}" --repo "${REPO_SLUG}" --title "AruShell ${RELEASE_TAG}" --notes "${NOTES}"
    [ -f "${ZIP_ASSET}" ] && gh release upload "${RELEASE_TAG}" "${ZIP_ASSET}" --repo "${REPO_SLUG}" --clobber || true
else
    if [ -f "${ZIP_ASSET}" ]; then
        gh release create "${RELEASE_TAG}" "${ZIP_ASSET}" --repo "${REPO_SLUG}" --title "AruShell ${RELEASE_TAG}" --notes "${NOTES}"
    else
        gh release create "${RELEASE_TAG}" --repo "${REPO_SLUG}" --title "AruShell ${RELEASE_TAG}" --notes "${NOTES}"
    fi
fi

rm -rf "${TMP_REPO}"
echo "Готово! https://github.com/${REPO_SLUG}/releases/tag/${RELEASE_TAG}"
