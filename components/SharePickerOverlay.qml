import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import "../services"

/**
 * Material Design 3 Expressive Screen-Share Picker (replaces default hyprland-share-picker):
 * - Live ScreencopyView monitor previews
 * - Clean Windows list & one-click Region selector (slurp)
 * - Dynamic Material You palette + Google Sans typography + smooth animations
 */
PanelWindow {
    id: spWin

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "arushell-share-picker"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"

    property int tabIndex: 0 // 0: Экраны, 1: Окна, 2: Область
    property bool shown: false

    Item {
        id: rootItem
        anchors.fill: parent
        focus: true

        Component.onCompleted: {
            forceActiveFocus()
            Qt.callLater(function() { spWin.shown = true })
        }

        Keys.onEscapePressed: SharePickerState.cancel()

        // Dimmed backdrop
        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0, 0, 0, spWin.shown ? 0.54 : 0.0)
            Behavior on color { ColorAnimation { duration: 180 } }
            MouseArea {
                anchors.fill: parent
                onClicked: SharePickerState.cancel()
            }
        }

        function findToplevel(cls, title) {
            const list = ToplevelManager.toplevels.values || []
            const tLow = String(title || "").toLowerCase()
            const cLow = String(cls || "").toLowerCase()
            for (let i = 0; i < list.length; i++) {
                const tl = list[i]
                if (!tl) continue
                if (String(tl.title || "").toLowerCase() === tLow && String(tl.appId || "").toLowerCase() === cLow) return tl
            }
            for (let i = 0; i < list.length; i++) {
                const tl = list[i]
                if (!tl) continue
                if (tLow !== "" && String(tl.title || "").toLowerCase() === tLow) return tl
            }
            for (let i = 0; i < list.length; i++) {
                const tl = list[i]
                if (!tl) continue
                const aid = String(tl.appId || "").toLowerCase()
                if (cLow !== "" && aid !== "" && (aid === cLow || aid.indexOf(cLow) !== -1 || cLow.indexOf(aid) !== -1)) return tl
            }
            return null
        }

        // Centered Material 3 Card
        Rectangle {
            id: dialogCard
            anchors.centerIn: parent
            width: Math.min(parent.width - 64, 780)
            height: Math.min(parent.height - 84, 580)
            radius: 30
            color: MusicState.m3SurfaceContainer
            border.width: 1
            border.color: MusicState.m3OutlineVariant
            clip: true

            opacity: spWin.shown ? 1.0 : 0.0
            scale: spWin.shown ? 1.0 : 0.94
            Behavior on opacity { M3Anim { duration: 220 } }
            Behavior on scale   { M3Anim { duration: 280 } }

            MouseArea { anchors.fill: parent }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 22
                spacing: 14

                // Header
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Item {
                        Layout.preferredWidth: 38
                        Layout.preferredHeight: 38
                        M3Shape {
                            anchors.fill: parent
                            shape: "cookie6"
                            fillColor: MusicState.m3PrimaryContainer
                        }
                        SysIcon {
                            anchors.centerIn: parent
                            name: "screenshot"
                            size: 17
                            color: MusicState.m3OnPrimaryContainer
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Text {
                            text: "Демонстрация экрана"
                            color: MusicState.m3OnSurface
                            font.family: MusicState.fontUi
                            font.pixelSize: 16
                            font.weight: Font.Bold
                        }
                        Text {
                            text: "Выберите монитор, окно или область для трансляции"
                            color: MusicState.m3OnSurfaceVariant
                            font.family: MusicState.fontUi
                            font.pixelSize: 11
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 34; Layout.preferredHeight: 34; radius: 17
                        color: spClsMa.containsMouse ? MusicState.m3ErrorContainer : MusicState.m3SurfaceContainerHigh
                        Behavior on color { ColorAnimation { duration: 140 } }
                        SysIcon { anchors.centerIn: parent; name: "close"; size: 14; color: spClsMa.containsMouse ? MusicState.m3OnErrorContainer : MusicState.m3OnSurface }
                        MouseArea { id: spClsMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: SharePickerState.cancel() }
                    }
                }

                // M3 Segmented Pill Tabs
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 42
                    radius: 21
                    color: MusicState.m3SurfaceContainerHigh

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 4
                        spacing: 4

                        Repeater {
                            model: [
                                { idx: 0, label: "Экраны (" + SharePickerState.monitors.length + ")" },
                                { idx: 1, label: "Окна (" + SharePickerState.windows.length + ")" },
                                { idx: 2, label: "Область" }
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool isSel: spWin.tabIndex === modelData.idx
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: 17
                                color: isSel ? MusicState.m3Primary : (tbMa.containsMouse ? MusicState.m3SurfaceContainerHighest : "transparent")
                                Behavior on color { ColorAnimation { duration: 150 } }

                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.label
                                    color: isSel ? MusicState.m3OnPrimary : MusicState.m3OnSurface
                                    font.family: MusicState.fontUi
                                    font.pixelSize: 12
                                    font.weight: isSel ? Font.Bold : Font.Medium
                                }

                                MouseArea {
                                    id: tbMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: spWin.tabIndex = modelData.idx
                                }
                            }
                        }
                    }
                }

                // TAB 0: Monitors with Live ScreencopyView Previews
                GridView {
                    visible: spWin.tabIndex === 0
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    cellWidth: SharePickerState.monitors.length <= 1 ? width : Math.floor(width / 2)
                    cellHeight: SharePickerState.monitors.length <= 1 ? Math.min(height, 270) : 200
                    model: SharePickerState.monitors

                    delegate: Item {
                        required property var modelData
                        width: GridView.view.cellWidth
                        height: GridView.view.cellHeight

                        readonly property var qsScreen: {
                            const screens = Quickshell.screens
                            for (let i = 0; i < screens.length; i++) {
                                if (screens[i].name === modelData.name) return screens[i]
                            }
                            return screens.length > 0 ? screens[0] : null
                        }

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 6
                            radius: 22
                            color: monCardMa.containsMouse ? MusicState.m3PrimaryContainer : MusicState.m3SurfaceContainerHigh
                            border.width: monCardMa.containsMouse ? 2 : 1
                            border.color: monCardMa.containsMouse ? MusicState.m3Primary : MusicState.m3OutlineVariant
                            Behavior on color { ColorAnimation { duration: 150 } }

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 10
                                spacing: 8

                                ClippingRectangle {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: 15
                                    color: "#0A0B0E"

                                    ScreencopyView {
                                        anchors.fill: parent
                                        captureSource: qsScreen
                                        live: spWin.tabIndex === 0
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.name + " · " + modelData.desc
                                        color: monCardMa.containsMouse ? MusicState.m3OnPrimaryContainer : MusicState.m3OnSurface
                                        font.family: MusicState.fontUi
                                        font.pixelSize: 12
                                        font.weight: Font.Bold
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        text: modelData.width + "×" + modelData.height + " · " + modelData.refresh + " Гц"
                                        color: monCardMa.containsMouse ? MusicState.m3OnPrimaryContainer : MusicState.m3OnSurfaceVariant
                                        font.family: MusicState.fontUi
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                    }
                                }
                            }

                            MouseArea {
                                id: monCardMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: SharePickerState.pickScreen(modelData.name)
                            }
                        }
                    }
                }

                // TAB 1: Open Windows Grid with Live ScreencopyView Previews
                GridView {
                    visible: spWin.tabIndex === 1
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    cellWidth: Math.floor(width / 2)
                    cellHeight: 204
                    model: SharePickerState.windows

                    delegate: Item {
                        required property var modelData
                        width: GridView.view.cellWidth
                        height: GridView.view.cellHeight

                        readonly property var matchedTl: spWin.tabIndex === 1 ? rootItem.findToplevel(modelData.cls, modelData.title) : null

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 6
                            radius: 20
                            color: winCardMa.containsMouse ? MusicState.m3PrimaryContainer : MusicState.m3SurfaceContainerHigh
                            border.width: winCardMa.containsMouse ? 2 : 1
                            border.color: winCardMa.containsMouse ? MusicState.m3Primary : MusicState.m3OutlineVariant
                            Behavior on color { ColorAnimation { duration: 140 } }

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 9
                                spacing: 7

                                // Live Window Preview via Wayland ScreencopyView
                                ClippingRectangle {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: 13
                                    color: "#0A0B0E"

                                    // Fallback centered icon if window preview unavailable
                                    IconImage {
                                        anchors.centerIn: parent
                                        width: 40; height: 40
                                        implicitSize: 40
                                        opacity: 0.7
                                        source: Quickshell.iconPath(modelData.cls, true) || Quickshell.iconPath(String(modelData.cls || "").toLowerCase(), true) || Quickshell.iconPath("application-x-executable", true)
                                    }

                                    ScreencopyView {
                                        anchors.fill: parent
                                        visible: matchedTl !== null
                                        captureSource: matchedTl
                                        live: spWin.tabIndex === 1
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    IconImage {
                                        Layout.preferredWidth: 18; Layout.preferredHeight: 18
                                        implicitSize: 18
                                        source: Quickshell.iconPath(modelData.cls, true) || Quickshell.iconPath(String(modelData.cls || "").toLowerCase(), true) || Quickshell.iconPath("application-x-executable", true)
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 0
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.title
                                            color: winCardMa.containsMouse ? MusicState.m3OnPrimaryContainer : MusicState.m3OnSurface
                                            font.family: MusicState.fontUi
                                            font.pixelSize: 12
                                            font.weight: Font.Bold
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.cls
                                            color: winCardMa.containsMouse ? MusicState.m3OnPrimaryContainer : MusicState.m3OnSurfaceVariant
                                            opacity: 0.85
                                            font.family: MusicState.fontUi
                                            font.pixelSize: 10
                                            elide: Text.ElideRight
                                        }
                                    }
                                }
                            }

                            MouseArea {
                                id: winCardMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: SharePickerState.pickWindow(modelData.id)
                            }
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: SharePickerState.windows.length === 0
                        text: "Нет открытых окон для трансляции"
                        color: MusicState.m3OnSurfaceVariant
                        font.family: MusicState.fontUi
                        font.pixelSize: 13
                    }
                }

                // TAB 2: Region Selector (slurp)
                Item {
                    visible: spWin.tabIndex === 2
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Rectangle {
                        anchors.centerIn: parent
                        width: 280; height: 140; radius: 24
                        color: regPickMa.containsMouse ? MusicState.m3PrimaryContainer : MusicState.m3SurfaceContainerHigh
                        border.width: 1
                        border.color: regPickMa.containsMouse ? MusicState.m3Primary : MusicState.m3OutlineVariant
                        Behavior on color { ColorAnimation { duration: 150 } }

                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: 10
                            SysIcon { Layout.alignment: Qt.AlignHCenter; name: "edit"; size: 28; color: regPickMa.containsMouse ? MusicState.m3OnPrimaryContainer : MusicState.m3Primary }
                            Text { Layout.alignment: Qt.AlignHCenter; text: "Выделить область на экране"; color: regPickMa.containsMouse ? MusicState.m3OnPrimaryContainer : MusicState.m3OnSurface; font.family: MusicState.fontUi; font.pixelSize: 13; font.weight: Font.Bold }
                            Text { Layout.alignment: Qt.AlignHCenter; text: "Откроется рамка выделения (slurp)"; color: MusicState.m3OnSurfaceVariant; font.family: MusicState.fontUi; font.pixelSize: 11 }
                        }

                        MouseArea {
                            id: regPickMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: SharePickerState.pickRegion()
                        }
                    }
                }

                // Footer: Remember choice toggle + Cancel
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Rectangle {
                            Layout.preferredWidth: 42; Layout.preferredHeight: 24; radius: 12
                            color: SharePickerState.allowToken ? MusicState.m3Primary : MusicState.m3SurfaceContainerHigh
                            Rectangle {
                                width: 18; height: 18; radius: 9; y: 3
                                x: SharePickerState.allowToken ? 21 : 3
                                color: SharePickerState.allowToken ? MusicState.m3OnPrimary : MusicState.m3OnSurfaceVariant
                                Behavior on x { M3Anim { duration: 200 } }
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: SharePickerState.allowToken = !SharePickerState.allowToken }
                        }

                        Text {
                            text: "Запомнить выбор для этого приложения"
                            color: MusicState.m3OnSurfaceVariant
                            font.family: MusicState.fontUi
                            font.pixelSize: 11
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: SharePickerState.allowToken = !SharePickerState.allowToken }
                        }
                    }

                    Rectangle {
                        Layout.preferredHeight: 36; Layout.preferredWidth: 96; radius: 18
                        color: cancelBtnMa.containsMouse ? MusicState.m3SurfaceContainerHighest : MusicState.m3SurfaceContainerHigh
                        Behavior on color { ColorAnimation { duration: 140 } }
                        Text { anchors.centerIn: parent; text: "Отмена"; color: MusicState.m3OnSurface; font.family: MusicState.fontUi; font.pixelSize: 12; font.weight: Font.SemiBold }
                        MouseArea { id: cancelBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: SharePickerState.cancel() }
                    }
                }
            }
        }
    }
}
