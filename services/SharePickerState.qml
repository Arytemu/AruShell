pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property bool active: false
    property var monitors: []
    property var windows: []
    property bool allowToken: false
    property string _resPath: ""

    function openRequest(reqPath, resPath) {
        _resPath = resPath || ""
        allowToken = false
        monitors = []
        windows = []
        readProc.buf = ""
        readProc.command = ["cat", reqPath]
        readProc.running = true
    }

    function _writeResult(textVal) {
        active = false
        if (!_resPath) return
        writeProc.command = ["bash", "-c", "printf '%s' \"$1\" > \"$2\"", "_", textVal, _resPath]
        writeProc.running = true
    }

    function pickScreen(monName) {
        const prefix = allowToken ? "[SELECTION]r/" : "[SELECTION]/"
        _writeResult(prefix + "screen:" + monName)
    }

    function pickWindow(winId) {
        const prefix = allowToken ? "[SELECTION]r/" : "[SELECTION]/"
        _writeResult(prefix + "window:" + winId)
    }

    function pickRegion() {
        active = false
        regionProc.command = [
            "bash", "-c",
            "if ! command -v slurp >/dev/null 2>&1; then echo CANCEL; exit 0; fi; " +
            "G=$(slurp -f '%o@%x,%y,%w,%h' 2>/dev/null || true); " +
            "if [ -z \"$G\" ]; then echo CANCEL; else echo \"$G\"; fi"
        ]
        regionProc.running = true
    }

    function cancel() {
        _writeResult("CANCEL")
    }

    Process {
        id: readProc
        property string buf: ""
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: function(line) { readProc.buf += line }
        }
        onExited: {
            try {
                const d = JSON.parse(readProc.buf)
                root.monitors = Array.isArray(d.monitors) ? d.monitors : []
                root.windows = Array.isArray(d.windows) ? d.windows : []
            } catch (e) {
                root.monitors = []
                root.windows = []
            }
            readProc.buf = ""
            root.active = true
        }
    }

    Process {
        id: regionProc
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: function(line) {
                const s = line.trim()
                if (!s || s === "CANCEL") {
                    root._writeResult("CANCEL")
                } else {
                    const prefix = root.allowToken ? "[SELECTION]r/" : "[SELECTION]/"
                    root._writeResult(prefix + "region:" + s)
                }
            }
        }
    }

    Process {
        id: writeProc
    }
}
