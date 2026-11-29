import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import "../services"

/**
 * Fullscreen 3D-Skewed Parallelogram Wallpaper Carousel (inspired by motor-dev/wallpaperCarousel / ilyamiro):
 * - Skewed parallelogram frames (-0.35 shear) with counter-skewed un-distorted wallpaper images inside
 * - Smooth falloff scale/opacity + 1.6x confirm zoom-out burst
 * - Keyboard: Left/Right, H/L, A/D, Home/End, Ctrl+F (search), Enter (apply), Esc (close)
 * - Mouse wheel & click to pick; folder management lives cleanly in SettingsWindow
 */
PanelWindow {
    id: wpWin

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "arushell-wallpapers"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"

    property bool shown: false
    property bool searchVisible: false
    property string searchText: ""
    property int confirmingIndex: -1

    readonly property int itemWidth: 300
    readonly property int itemHeight: 420
    readonly property real skewFactor: -0.35
    readonly property int borderWidth: 3

    // Filtered list (folder + Ctrl+F filename search)
    readonly property var displayWallpapers: {
        const base = WallpaperState.filteredWallpapers || []
        const q = searchText.trim().toLowerCase()
        if (!q) return base
        const out = []
        for (let i = 0; i < base.length; i++) {
            const wp = base[i]
            if (String(wp.name || "").toLowerCase().indexOf(q) !== -1 ||
                String(wp.folder || "").toLowerCase().indexOf(q) !== -1) {
                out.push(wp)
            }
        }
        return out
    }

    Timer {
        id: confirmTimer
        interval: 260
        repeat: false
        property string pendingPath: ""
        property string pendingName: ""
        onTriggered: {
            wpWin.confirmingIndex = -1
            if (pendingPath !== "") {
                ShellConfig.wallpaperPath = pendingPath
                WallpaperState._initialPath = pendingPath
                ShellConfig.save()
                WallpaperState.extractWallpaperColor(pendingPath)
                WallpaperState.syncSddm(pendingPath)
                SystemState.showOsd("palette", "Обои", 1.0, pendingName || "Применено", false)
            }
            WallpaperState.open = false
        }
    }

    property double _lastWheelMs: 0
    property bool _userNavigated: false
    property string _prevBgPath: ShellConfig.wallpaperPath || ""
    property string _curBgPath: ShellConfig.wallpaperPath || ""
    property real expandT: 1.0

    property bool _pendingExpand: false

    NumberAnimation {
        id: expandAnim
        target: wpWin
        property: "expandT"
        from: 0.0
        to: 1.0
        duration: 560
        easing.type: Easing.OutCubic
        onFinished: {
            if (wpWin._curBgPath !== "" && ShellConfig.wallpaperPath !== wpWin._curBgPath) {
                ShellConfig.wallpaperPath = wpWin._curBgPath
            }
        }
    }

    function stepWheel(deltaY) {
        const list = wpWin.displayWallpapers
        if (list.length === 0 || wpWin.confirmingIndex >= 0 || deltaY === 0) return
        const now = Date.now()
        if (now - _lastWheelMs < 75) return
        _lastWheelMs = now
        const step = deltaY > 0 ? -1 : 1
        wpWin._userNavigated = true
        listView.currentIndex = (listView.currentIndex + step + list.length) % list.length
    }

    function applyCurrentLive(idx) {
        const list = wpWin.displayWallpapers
        if (idx < 0 || idx >= list.length) return
        const wp = list[idx]
        if (!wp || !wp.path) return
        if (wpWin._curBgPath !== wp.path) {
            wpWin._prevBgPath = wpWin._curBgPath || ShellConfig.wallpaperPath || ""
            expandAnim.stop()
            wpWin.expandT = 0.0
            wpWin._pendingExpand = true
            wpWin._curBgPath = wp.path
            WallpaperState.extractWallpaperColor(wp.path)
            // If Qt already had this wallpaper decoded in cache, start immediately
            if (expandingImg.status === Image.Ready) {
                wpWin._pendingExpand = false
                expandAnim.restart()
            }
        }
        autoSaveTimer.pendingPath = wp.path
        autoSaveTimer.restart()
    }

    Timer {
        id: autoSaveTimer
        interval: 620
        repeat: false
        property string pendingPath: ""
        onTriggered: {
            if (pendingPath !== "" && wpWin._curBgPath === pendingPath) {
                ShellConfig.wallpaperPath = pendingPath
                WallpaperState._initialPath = pendingPath
                ShellConfig.save()
                WallpaperState.syncSddm(pendingPath)
            }
        }
    }

    Timer {
        id: closeTimer
        interval: 160
        repeat: false
        onTriggered: {
            const finalPath = wpWin._curBgPath || ShellConfig.wallpaperPath
            if (wpWin._userNavigated && finalPath !== "") {
                ShellConfig.wallpaperPath = finalPath
                WallpaperState._initialPath = finalPath
                ShellConfig.save()
                WallpaperState.syncSddm(finalPath)
            }
            WallpaperState.open = false
        }
    }

    function requestCancel() {
        if (confirmingIndex >= 0 || closeTimer.running) return
        wpWin.shown = false
        closeTimer.restart()
    }

    function confirmPick(idx) {
        if (confirmingIndex >= 0) return
        const list = wpWin.displayWallpapers
        if (idx < 0 || idx >= list.length) return
        const wp = list[idx]
        if (!wp || !wp.path) return
        wpWin.confirmingIndex = idx
        confirmTimer.pendingPath = wp.path
        confirmTimer.pendingName = wp.name || ""
        confirmTimer.restart()
    }

    function syncHighlight() {
        const list = wpWin.displayWallpapers
        if (list.length === 0) return
        const cur = ShellConfig.wallpaperPath || ""
        let target = 0
        for (let i = 0; i < list.length; i++) {
            if (list[i].path === cur) {
                target = i
                break
            }
        }
        listView.currentIndex = target
        listView.positionViewAtIndex(target, ListView.Center)
    }

    Item {
        id: rootItem
        anchors.fill: parent
        focus: true

        opacity: wpWin.shown ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: wpWin.shown ? 180 : 140; easing.type: Easing.OutCubic } }

        Component.onCompleted: {
            forceActiveFocus()
            wpWin.syncHighlight()
            Qt.callLater(function() { wpWin.shown = true })
        }

        Connections {
            target: WallpaperState
            function onSelectedFolderChanged() {
                wpWin.syncHighlight()
            }
            function onWallpapersChanged() {
                wpWin.syncHighlight()
            }
        }

        Keys.onPressed: function(event) {
            const list = wpWin.displayWallpapers
            if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_F) {
                wpWin.searchVisible = true
                searchInput.forceActiveFocus()
                event.accepted = true
                return
            }
            if (event.key === Qt.Key_Slash && !wpWin.searchVisible) {
                wpWin.searchVisible = true
                searchInput.forceActiveFocus()
                event.accepted = true
                return
            }
            if (event.key === Qt.Key_Escape) {
                if (wpWin.searchVisible) {
                    if (wpWin.searchText !== "") {
                        wpWin.searchText = ""
                        searchInput.text = ""
                    } else {
                        wpWin.searchVisible = false
                        rootItem.forceActiveFocus()
                    }
                } else {
                    wpWin.requestCancel()
                }
                event.accepted = true
            } else if (event.key === Qt.Key_Left || event.key === Qt.Key_H || event.key === Qt.Key_A) {
                if (list.length > 0) {
                    wpWin._userNavigated = true
                    listView.currentIndex = (listView.currentIndex - 1 + list.length) % list.length
                }
                event.accepted = true
            } else if (event.key === Qt.Key_Right || event.key === Qt.Key_L || event.key === Qt.Key_D) {
                if (list.length > 0) {
                    wpWin._userNavigated = true
                    listView.currentIndex = (listView.currentIndex + 1) % list.length
                }
                event.accepted = true
            } else if (event.key === Qt.Key_Home) {
                if (list.length > 0) { wpWin._userNavigated = true; listView.currentIndex = 0 }
                event.accepted = true
            } else if (event.key === Qt.Key_End) {
                if (list.length > 0) { wpWin._userNavigated = true; listView.currentIndex = list.length - 1 }
                event.accepted = true
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                wpWin.confirmPick(listView.currentIndex)
                event.accepted = true
            }
        }

        // Layer 0: Previous wallpaper stays steady underneath during expansion
        Image {
            anchors.fill: parent
            visible: wpWin._prevBgPath !== "" && wpWin._userNavigated
            source: wpWin._prevBgPath !== "" ? ("file://" + WallpaperState.thumbForPath(wpWin._prevBgPath)) : ""
            sourceSize: Qt.size(Math.max(1280, Math.round(parent.width)), Math.max(720, Math.round(parent.height)))
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            smooth: true
            z: 0
        }

        // Layer 1: New wallpaper expands directly out of the center parallelogram over the old wallpaper!
        ClippingRectangle {
            id: expandingBg
            visible: wpWin._curBgPath !== "" && wpWin._userNavigated && expandingImg.status === Image.Ready
            anchors.centerIn: parent
            z: 1
            color: "transparent"
            border.width: wpWin.expandT < 0.96 ? 2 : 0
            border.color: MusicState.m3Primary

            readonly property real startW: wpWin.itemWidth * 1.10
            readonly property real startH: wpWin.itemHeight * 1.10
            readonly property real curSkew: wpWin.skewFactor * (1.0 - wpWin.expandT)

            width: startW + (rootItem.width + 80 - startW) * wpWin.expandT
            height: startH + (rootItem.height + 40 - startH) * wpWin.expandT
            radius: Math.round(14 * (1.0 - wpWin.expandT))

            transform: Matrix4x4 {
                property real s: expandingBg.curSkew
                matrix: Qt.matrix4x4(
                    1, s, 0, -s * expandingBg.height / 2,
                    0, 1, 0, 0,
                    0, 0, 1, 0,
                    0, 0, 0, 1
                )
            }

            Image {
                id: expandingImg
                anchors.centerIn: parent
                width: rootItem.width + Math.abs(expandingBg.curSkew) * rootItem.height * 2 + 40
                height: rootItem.height + 40
                source: wpWin._curBgPath !== "" ? ("file://" + WallpaperState.thumbForPath(wpWin._curBgPath)) : ""
                sourceSize: Qt.size(Math.min(1920, Math.max(1280, Math.round(rootItem.width))), Math.min(1080, Math.max(720, Math.round(rootItem.height))))
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true
                smooth: true
                onStatusChanged: {
                    if (status === Image.Ready && wpWin._pendingExpand) {
                        wpWin._pendingExpand = false
                        expandAnim.restart()
                    }
                }

                transform: Matrix4x4 {
                    property real s: -expandingBg.curSkew
                    matrix: Qt.matrix4x4(
                        1, s, 0, -s * expandingImg.height / 2,
                        0, 1, 0, 0,
                        0, 0, 1, 0,
                        0, 0, 0, 1
                    )
                }
            }
        }

        // Fullscreen semi-transparent scrim (lets you see live expanding wallpaper preview cleanly!)
        Rectangle {
            anchors.fill: parent
            z: 2
            color: Qt.rgba(0, 0, 0, 0.48)
            MouseArea {
                anchors.fill: parent
                onClicked: wpWin.requestCancel()
                onWheel: function(wheel) {
                    wpWin.stepWheel(wheel.angleDelta.y)
                    wheel.accepted = true
                }
            }
        }

        // Top Subtle Folder Filter Bar (shown when multiple folders exist)
        Flickable {
            visible: WallpaperState.folders.length > 2 && wpWin.confirmingIndex < 0
            anchors {
                top: parent.top
                horizontalCenter: parent.horizontalCenter
                topMargin: 32
            }
            width: Math.min(parent.width - 96, topFolderRow.implicitWidth)
            height: 34
            contentWidth: topFolderRow.implicitWidth
            contentHeight: 34
            clip: true
            z: 30
            boundsBehavior: Flickable.StopAtBounds

            Row {
                id: topFolderRow
                spacing: 8
                height: 34

                Repeater {
                    model: WallpaperState.folders
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool isSel: WallpaperState.selectedFolder === modelData.name
                        height: 32
                        anchors.verticalCenter: parent.verticalCenter
                        width: tfTxt.implicitWidth + 24
                        radius: 16
                        color: isSel
                            ? MusicState.m3Primary
                            : (tfMa.containsMouse ? MusicState.m3SurfaceContainerHighest : Qt.rgba(MusicState.m3SurfaceContainer.r, MusicState.m3SurfaceContainer.g, MusicState.m3SurfaceContainer.b, 0.86))
                        border.width: 1
                        border.color: isSel ? MusicState.m3Primary : MusicState.m3OutlineVariant
                        Behavior on color { ColorAnimation { duration: 140 } }

                        Text {
                            id: tfTxt
                            anchors.centerIn: parent
                            text: modelData.label + "  " + modelData.count
                            color: isSel ? MusicState.m3OnPrimary : MusicState.m3OnSurface
                            font.family: MusicState.fontUi
                            font.pixelSize: 11
                            font.weight: isSel ? Font.Bold : Font.Medium
                        }

                        MouseArea {
                            id: tfMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: WallpaperState.setFolder(modelData.name)
                        }
                    }
                }
            }
        }

        // Fullscreen 3D-Skewed Parallelogram Carousel
        ListView {
            id: listView
            anchors.fill: parent
            z: 10
            orientation: ListView.Horizontal
            spacing: 28
            clip: false
            interactive: false
            highlightRangeMode: ListView.StrictlyEnforceRange
            preferredHighlightBegin: (width - wpWin.itemWidth) / 2
            preferredHighlightEnd: (width + wpWin.itemWidth) / 2
            highlightMoveDuration: 320
            model: wpWin.displayWallpapers
            onCurrentIndexChanged: {
                if (wpWin.shown && wpWin._userNavigated && wpWin.confirmingIndex < 0) {
                    wpWin.applyCurrentLive(currentIndex)
                }
            }

            delegate: Item {
                id: delegateRoot
                width: wpWin.itemWidth
                height: wpWin.itemHeight
                anchors.verticalCenter: parent ? parent.verticalCenter : undefined

                required property var modelData
                required property int index

                readonly property bool isCurrent: ListView.isCurrentItem
                readonly property int distFromCenter: Math.abs(index - listView.currentIndex)
                readonly property real falloff: 1.0 / (1.0 + distFromCenter * distFromCenter)

                z: wpWin.confirmingIndex === index ? 100 : (isCurrent ? 10 : Math.max(1, 10 - distFromCenter))

                MouseArea {
                    id: delegateMouseArea
                    x: wpWin.skewFactor * wpWin.itemHeight / 2
                    width: parent.width
                    height: parent.height
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (delegateRoot.isCurrent) {
                            wpWin.confirmPick(delegateRoot.index)
                        } else {
                            wpWin._userNavigated = true
                            listView.currentIndex = delegateRoot.index
                        }
                    }
                    onWheel: function(wheel) {
                        wpWin.stepWheel(wheel.angleDelta.y)
                        wheel.accepted = true
                    }
                }

                Item {
                    anchors.centerIn: parent
                    width: wpWin.itemWidth
                    height: wpWin.itemHeight

                    readonly property bool isConfirmed: wpWin.confirmingIndex === delegateRoot.index
                    readonly property bool isOtherConfirming: wpWin.confirmingIndex >= 0 && !isConfirmed
                    readonly property bool isHovered: delegateMouseArea.containsMouse && wpWin.confirmingIndex < 0
                    readonly property real baseScale: 0.76
                    readonly property real scaleRange: 0.34 // 0.76 .. 1.10

                    scale: isConfirmed
                        ? 1.55
                        : isOtherConfirming
                            ? (baseScale + scaleRange * delegateRoot.falloff) * 0.82
                            : isHovered
                                ? baseScale + (scaleRange + 0.08) * delegateRoot.falloff
                                : baseScale + scaleRange * delegateRoot.falloff

                    opacity: isConfirmed
                        ? 0.0
                        : isOtherConfirming
                            ? 0.0
                            : isHovered
                                ? Math.min(1.0, 0.25 + 0.85 * delegateRoot.falloff)
                                : 0.14 + 0.86 * delegateRoot.falloff

                    Behavior on scale {
                        NumberAnimation { duration: 280; easing.type: Easing.OutBack; easing.overshoot: 1.05 }
                    }
                    Behavior on opacity {
                        NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
                    }

                    // Signature parallelogram 3D-skew transform
                    transform: Matrix4x4 {
                        property real s: wpWin.skewFactor
                        matrix: Qt.matrix4x4(
                            1, s, 0, 0,
                            0, 1, 0, 0,
                            0, 0, 1, 0,
                            0, 0, 0, 1
                        )
                    }

                    // Outer frame border (highlighted in M3 primary)
                    Rectangle {
                        anchors.fill: parent
                        radius: 14
                        color: delegateRoot.isCurrent ? MusicState.m3Primary : Qt.rgba(1, 1, 1, 0.14)
                        Behavior on color { ColorAnimation { duration: 180 } }

                        ClippingRectangle {
                            anchors.fill: parent
                            anchors.margins: delegateRoot.isCurrent ? wpWin.borderWidth : 1
                            radius: delegateRoot.isCurrent ? 11 : 13
                            color: "#0A0B0E"

                            // Counter-skewed wallpaper image centered around mid-height (zero black corner gaps!)
                            Image {
                                id: cardImg
                                anchors.centerIn: parent
                                width: parent.width + Math.abs(wpWin.skewFactor) * parent.height * 2 + 24
                                height: parent.height + 12
                                source: "file://" + (delegateRoot.modelData.thumb || delegateRoot.modelData.path)
                                sourceSize: Qt.size(720, 520)
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                smooth: true

                                transform: Matrix4x4 {
                                    property real s: -wpWin.skewFactor
                                    matrix: Qt.matrix4x4(
                                        1, s, 0, -s * cardImg.height / 2,
                                        0, 1, 0, 0,
                                        0, 0, 1, 0,
                                        0, 0, 0, 1
                                    )
                                }
                            }

                            // Subtle VIDEO / GIF badge on animated wallpaper cards
                            Rectangle {
                                visible: delegateRoot.modelData.mediaType === "video" || delegateRoot.modelData.mediaType === "gif"
                                anchors {
                                    top: parent.top
                                    right: parent.right
                                    topMargin: 10
                                    rightMargin: 10
                                }
                                height: 22
                                width: mediaTagTxt.implicitWidth + 14
                                radius: 11
                                color: Qt.rgba(0, 0, 0, 0.68)
                                border.width: 1
                                border.color: MusicState.m3Primary
                                Text {
                                    id: mediaTagTxt
                                    anchors.centerIn: parent
                                    text: delegateRoot.modelData.mediaType === "video" ? "▶ VIDEO" : "GIF"
                                    color: "#FFFFFF"
                                    font.family: MusicState.fontUi
                                    font.pixelSize: 10
                                    font.weight: Font.Bold
                                }
                            }
                        }
                    }
                }
            }
        }

        // Empty state
        ColumnLayout {
            anchors.centerIn: parent
            visible: wpWin.displayWallpapers.length === 0 && !WallpaperState.scanning
            spacing: 10
            z: 20

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: wpWin.searchText !== "" ? "Ничего не найдено по запросу «" + wpWin.searchText + "»" : "Обои не найдены"
                color: "#FFFFFF"
                font.family: MusicState.fontUi
                font.pixelSize: 18
                font.weight: Font.Bold
            }
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: "Добавьте папки с обоями в Настройки → Внешний вид → Папки с обоями"
                color: "#BBBBBB"
                font.family: MusicState.fontUi
                font.pixelSize: 12
            }
        }

        // Bottom Minimal Info + Ctrl+F Search Bar
        ColumnLayout {
            visible: wpWin.confirmingIndex < 0
            anchors {
                bottom: parent.bottom
                horizontalCenter: parent.horizontalCenter
                bottomMargin: 34
            }
            spacing: 10
            z: 30

            // Floating Ctrl+F Search Pill
            Rectangle {
                visible: wpWin.searchVisible
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 340
                Layout.preferredHeight: 40
                radius: 20
                color: MusicState.m3SurfaceContainer
                border.width: 1.5
                border.color: searchInput.activeFocus ? MusicState.m3Primary : MusicState.m3OutlineVariant

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 12
                    spacing: 8

                    SysIcon { name: "search"; size: 15; color: MusicState.m3Primary }

                    TextInput {
                        id: searchInput
                        Layout.fillWidth: true
                        color: MusicState.m3OnSurface
                        selectionColor: MusicState.m3PrimaryContainer
                        font.family: MusicState.fontUi
                        font.pixelSize: 13
                        clip: true
                        onTextChanged: {
                            wpWin.searchText = text
                            if (wpWin.displayWallpapers.length > 0) {
                                listView.currentIndex = 0
                            }
                        }
                        Keys.onEscapePressed: {
                            if (text !== "") {
                                text = ""
                                wpWin.searchText = ""
                            } else {
                                wpWin.searchVisible = false
                                rootItem.forceActiveFocus()
                            }
                        }
                        Keys.onReturnPressed: {
                            wpWin.confirmPick(listView.currentIndex)
                        }
                        Keys.onLeftPressed: {
                            const n = wpWin.displayWallpapers.length
                            if (n > 0) listView.currentIndex = (listView.currentIndex - 1 + n) % n
                        }
                        Keys.onRightPressed: {
                            const n = wpWin.displayWallpapers.length
                            if (n > 0) listView.currentIndex = (listView.currentIndex + 1) % n
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: searchInput.text === ""
                            text: "Поиск обоев по имени..."
                            color: MusicState.m3OnSurfaceVariant
                            opacity: 0.65
                            font.family: MusicState.fontUi
                            font.pixelSize: 13
                        }
                    }

                    SysIcon {
                        visible: searchInput.text !== ""
                        name: "close"; size: 13; color: MusicState.m3OnSurfaceVariant
                        MouseArea {
                            anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor
                            onClicked: { searchInput.text = ""; wpWin.searchText = "" }
                        }
                    }
                }
            }

            // Current Wallpaper Caption + Counter + Quick Search Trigger
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 12

                readonly property var curWp: wpWin.displayWallpapers[listView.currentIndex]

                Text {
                    text: parent.curWp ? parent.curWp.name : ""
                    color: "#FFFFFF"
                    font.family: MusicState.fontUi
                    font.pixelSize: 15
                    font.weight: Font.Bold
                }

                Text {
                    visible: wpWin.displayWallpapers.length > 0
                    text: (listView.currentIndex + 1) + " / " + wpWin.displayWallpapers.length
                    color: "#BBBBBB"
                    font.family: MusicState.fontUi
                    font.pixelSize: 12
                    font.weight: Font.Medium
                }

                Rectangle {
                    visible: !wpWin.searchVisible
                    Layout.preferredHeight: 26
                    Layout.preferredWidth: hintRow.implicitWidth + 18
                    radius: 13
                    color: srchPillMa.containsMouse ? MusicState.m3PrimaryContainer : Qt.rgba(1, 1, 1, 0.12)
                    Behavior on color { ColorAnimation { duration: 140 } }

                    RowLayout {
                        id: hintRow
                        anchors.centerIn: parent
                        spacing: 5
                        SysIcon { name: "search"; size: 12; color: srchPillMa.containsMouse ? MusicState.m3OnPrimaryContainer : "#FFFFFF" }
                        Text {
                            text: "Ctrl+F"
                            color: srchPillMa.containsMouse ? MusicState.m3OnPrimaryContainer : "#DDDDDD"
                            font.family: MusicState.fontUi
                            font.pixelSize: 11
                            font.weight: Font.Medium
                        }
                    }

                    MouseArea {
                        id: srchPillMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { wpWin.searchVisible = true; searchInput.forceActiveFocus() }
                    }
                }
            }
        }
    }
}
