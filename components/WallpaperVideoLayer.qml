import QtQuick
import QtMultimedia
import "../services"

Item {
    id: root
    anchors.fill: parent
    clip: true

    property string videoPath: ""
    property bool shouldPlay: true

    function syncPlayback() {
        const url = videoPath !== "" ? ("file://" + videoPath) : ""
        if (String(player.source) !== url) {
            player.stop()
            player.source = url
        }
        if (url !== "" && shouldPlay) {
            if (player.playbackState !== MediaPlayer.PlayingState) {
                player.play()
            }
        } else {
            if (player.playbackState === MediaPlayer.PlayingState) {
                player.pause()
            }
        }
    }

    onVideoPathChanged: syncPlayback()
    onShouldPlayChanged: syncPlayback()
    Component.onCompleted: syncPlayback()

    MediaPlayer {
        id: player
        loops: MediaPlayer.Infinite
        videoOutput: vidOut
    }

    VideoOutput {
        id: vidOut
        anchors.fill: parent
        fillMode: VideoOutput.PreserveAspectCrop
    }
}
