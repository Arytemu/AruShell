pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Wallpaper Scanner, Folder Filter, Caelestia Carousel State, Material You Extractor & Live SDDM Sync (SUPER + W).
 */
Singleton {
    id: root

    property bool open: false
    property var wallpapers: [] // [{ path, name, folder }]
    property string selectedFolder: "" // "" = All folders
    property int currentIndex: 0
    property bool scanning: false
    property string _lastColorPath: ""
    property string _initialPath: ""

    readonly property string _extractorScript: Quickshell.shellDir + "/services/extract_color.py"
    readonly property string _sddmSyncScript: Quickshell.shellDir + "/services/sddm_sync.py"
    readonly property string _wallScanScript: Quickshell.shellDir + "/services/wall_scan.py"
    readonly property string _venvPy: Quickshell.shellDir + "/.venv/bin/python3"

    function thumbForPath(path) {
        const list = wallpapers || []
        for (let i = 0; i < list.length; i++) {
            if (list[i].path === path && list[i].thumb) return list[i].thumb
        }
        return path || ""
    }

    readonly property var folders: {
        const counts = {}
        const order = []
        const list = wallpapers || []
        for (let i = 0; i < list.length; i++) {
            const f = list[i].folder || "Другие"
            if (!counts[f]) {
                counts[f] = 0
                order.push(f)
            }
            counts[f] += 1
        }
        const out = [{ name: "", label: "Все", count: list.length }]
        for (let j = 0; j < order.length; j++) {
            out.push({ name: order[j], label: order[j], count: counts[order[j]] })
        }
        return out
    }

    readonly property var filteredWallpapers: {
        const list = wallpapers || []
        if (!selectedFolder) return list
        const out = []
        for (let i = 0; i < list.length; i++) {
            if ((list[i].folder || "Другие") === selectedFolder) out.push(list[i])
        }
        return out
    }

    function toggle() {
        if (open) {
            cancelAndClose()
        } else {
            _initialPath = ShellConfig.wallpaperPath || ""
            ShellConfig.closeDesktopMenu()
            ShellConfig.settingsOpen = false
            SystemState.quickSettingsOpen = false
            SystemState.launcherOpen = false
            ClipboardState.open = false
            NotifState.closeAllPopups()
            open = true
            if (wallpapers.length === 0) scan()
            else syncIndexToCurrent()
        }
    }

    function setFolder(folderName) {
        selectedFolder = folderName || ""
        syncIndexToCurrent()
    }

    function syncIndexToCurrent() {
        const list = filteredWallpapers
        if (list.length === 0) {
            currentIndex = 0
            return
        }
        const cur = ShellConfig.wallpaperPath || ""
        for (let i = 0; i < list.length; i++) {
            if (list[i].path === cur) {
                currentIndex = i
                return
            }
        }
        currentIndex = 0
    }

    function previewIndex(idx) {
        const list = filteredWallpapers
        if (list.length === 0) return
        const clamped = ((idx % list.length) + list.length) % list.length
        currentIndex = clamped
        const wp = list[clamped]
        if (wp && wp.path) {
            ShellConfig.wallpaperPath = wp.path
            extractWallpaperColor(wp.path)
        }
    }

    function commitIndex(idx) {
        const list = filteredWallpapers
        if (list.length === 0) return
        const clamped = ((idx % list.length) + list.length) % list.length
        currentIndex = clamped
        const wp = list[clamped]
        if (wp && wp.path) {
            ShellConfig.wallpaperPath = wp.path
            _initialPath = wp.path
            ShellConfig.save()
            extractWallpaperColor(wp.path)
            syncSddm(wp.path)
            SystemState.showOsd("palette", "Обои", 1.0, wp.name || "Применено", false)
        }
        open = false
    }

    function selectIndex(idx) {
        previewIndex(idx)
    }

    function cancelAndClose() {
        if (_initialPath !== "" && ShellConfig.wallpaperPath !== _initialPath) {
            ShellConfig.wallpaperPath = _initialPath
            extractWallpaperColor(_initialPath)
        }
        open = false
    }

    function pickRandom() {
        const list = filteredWallpapers
        if (list.length === 0) return
        let idx = Math.floor(Math.random() * list.length)
        if (list.length > 1 && idx === currentIndex) idx = (idx + 1) % list.length
        previewIndex(idx)
    }

    function syncSddm(path) {
        const clean = String(path || ShellConfig.wallpaperPath || "").trim()
        if (!clean) return
        sddmSyncProc.running = false
        sddmSyncProc.command = [
            "bash", "-c",
            "PY=\"$1\"; SCRIPT=\"$2\"; IMG=\"$3\"; ACC=\"$4\"; " +
            "if [ -x \"$PY\" ] && \"$PY\" -c 'import PIL' >/dev/null 2>&1; then exec \"$PY\" \"$SCRIPT\" \"$IMG\" \"$ACC\"; " +
            "else exec python3 \"$SCRIPT\" \"$IMG\" \"$ACC\"; fi",
            "_", _venvPy, _sddmSyncScript, clean, ShellConfig.accentOverride || ""
        ]
        Qt.callLater(function() { sddmSyncProc.running = true })
    }

    function extractWallpaperColor(path) {
        const clean = String(path || "").trim()
        if (!clean || clean === _lastColorPath) return
        _lastColorPath = clean
        const imgPath = thumbForPath(clean)
        colorProc.running = false
        colorProc.command = [
            "bash", "-c",
            "PY=\"$1\"; SCRIPT=\"$2\"; IMG=\"$3\"; " +
            "if [ -x \"$PY\" ] && \"$PY\" -c 'import PIL' >/dev/null 2>&1; then exec \"$PY\" \"$SCRIPT\" \"$IMG\"; " +
            "else exec python3 \"$SCRIPT\" \"$IMG\"; fi",
            "_", _venvPy, _extractorScript, imgPath
        ]
        Qt.callLater(function() {
            colorProc.running = true
        })
    }

    function addCustomFolder(folderPath) {
        let clean = String(folderPath || "").trim(); if (clean.indexOf("file://") === 0) clean = clean.slice(7); clean = clean.replace(/\/+$/, "")
        if (!clean) return
        const list = (ShellConfig.wallpaperDirs || []).slice()
        if (list.indexOf(clean) === -1) {
            list.push(clean)
            ShellConfig.wallpaperDirs = list
            ShellConfig.save()
        }
        scan()
    }

    function removeCustomFolder(folderPath) {
        const list = (ShellConfig.wallpaperDirs || []).filter(function(d) { return d !== folderPath })
        ShellConfig.wallpaperDirs = list
        ShellConfig.save()
        if (selectedFolder !== "") selectedFolder = ""
        scan()
    }

    function browseFolderDialog() {
        if (browseProc.running) return
        browseProc.command = ["bash", "-c",
            "if command -v zenity >/dev/null 2>&1; then zenity --file-selection --directory --title='Выберите папку с обоями' 2>/dev/null; " +
            "elif command -v kdialog >/dev/null 2>&1; then kdialog --getexistingdirectory \"$HOME\" 2>/dev/null; " +
            "else echo ''; fi"
        ]
        browseProc.running = true
    }

    function scan() {
        if (scanProc.running) return
        scanning = true
        const customJson = JSON.stringify(ShellConfig.wallpaperDirs || [])
        scanProc.command = ["python3", _wallScanScript, customJson]
        scanProc.running = true
    }

    Connections {
        target: ShellConfig
        function onWallpaperPathChanged() {
            if (ShellConfig.wallpaperPath !== "") {
                root.extractWallpaperColor(ShellConfig.wallpaperPath)
            }
        }
        function onWallpaperDirsChanged() {
            if (ShellConfig._loaded) {
                root.scan()
            }
        }
        function on_LoadedChanged() {
            if (ShellConfig._loaded) {
                if (ShellConfig.wallpaperPath !== "") {
                    root.extractWallpaperColor(ShellConfig.wallpaperPath)
                    root.syncSddm(ShellConfig.wallpaperPath)
                }
                root.scan()
            }
        }
    }

    Process {
        id: sddmSyncProc
    }

    Process {
        id: colorProc
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: function(line) {
                const hex = line.trim()
                if (/^#[0-9a-fA-F]{6}$/.test(hex)) {
                    MusicState.wallSeedHex = hex
                }
            }
        }
    }

    Process {
        id: browseProc
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: function(line) {
                const p = line.trim()
                if (p !== "") root.addCustomFolder(p)
            }
        }
    }

    Process {
        id: scanProc
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: function(line) {
                const s = line.trim()
                if (!s.startsWith("[")) return
                try {
                    root.wallpapers = JSON.parse(s)
                    root.scanning = false
                    root.syncIndexToCurrent()
                    if (ShellConfig.wallpaperPath === "" && root.wallpapers.length > 0) {
                        ShellConfig.wallpaperPath = root.wallpapers[0].path
                        ShellConfig.save()
                        root.extractWallpaperColor(ShellConfig.wallpaperPath)
                        root.syncSddm(ShellConfig.wallpaperPath)
                    } else if (ShellConfig.wallpaperPath !== "") {
                        root.extractWallpaperColor(ShellConfig.wallpaperPath)
                    }
                } catch (e) {
                    root.scanning = false
                }
            }
        }
        onExited: root.scanning = false
    }

    Component.onCompleted: {
        if (ShellConfig._loaded) {
            if (ShellConfig.wallpaperPath !== "") {
                extractWallpaperColor(ShellConfig.wallpaperPath)
            }
            scan()
        }
    }
}
