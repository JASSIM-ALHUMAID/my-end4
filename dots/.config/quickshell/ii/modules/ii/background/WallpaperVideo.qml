pragma ComponentBehavior: Bound
import QtQuick
import QtMultimedia
import Quickshell
import Quickshell.Hyprland
import qs.modules.common
import qs.services

VideoOutput {
    id: root

    required property string path
    readonly property bool ready: player.mediaStatus === MediaPlayer.LoadedMedia || player.mediaStatus === MediaPlayer.BufferingMedia || player.mediaStatus === MediaPlayer.BufferedMedia
    readonly property bool shouldPlay: !GlobalStates.screenLocked
    property bool frameSeen: false

    signal decodeFailed()

    function syncPlayback(): void {
        if (!ready)
            return;

        if (shouldPlay)
            player.play();
        else
            player.pause();
    }

    fillMode: VideoOutput.PreserveAspectCrop

    Component.onDestruction: player.stop()

    onReadyChanged: syncPlayback()
    onShouldPlayChanged: syncPlayback()

    MediaPlayer {
        id: player

        source: root.path ? "file://" + root.path : ""
        videoOutput: root
        loops: Config.options.background.videoLoops === 0 ? MediaPlayer.Infinite : Config.options.background.videoLoops

        onMediaStatusChanged: {
            if (mediaStatus === MediaPlayer.EndOfMedia) {
                if (!Wallpapers.advance()) {
                    player.position = 0;
                    player.play();
                }
            }
        }

        audioOutput: AudioOutput {
            muted: true
        }
    }

    Connections {
        target: root.videoSink
        enabled: !root.frameSeen

        function onVideoFrameChanged(): void {
            root.frameSeen = true;
        }
    }

    Timer {
        interval: 3000
        running: !root.frameSeen && player.playbackState === MediaPlayer.PlayingState

        onTriggered: {
            if (!root.frameSeen)
                root.decodeFailed();
        }
    }
}
