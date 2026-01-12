import QtQuick 2.2
import Sailfish.Silica 1.0
import QtMultimedia 5.6

Page {
    id: videoPage

    property string videoUrl: ""
    property string previewUrl: ""
    property string altText: ""

    allowedOrientations: Orientation.All

    Component.onCompleted: {
        console.log("VideoPlayer loading: " + videoUrl)
        if (videoUrl) {
            video.source = videoUrl
            video.play()
            hideTimer.start()
        }
    }

    // Background
    Rectangle {
        anchors.fill: parent
        color: "black"
    }

    // Preview image (shown while video loads)
    Image {
        id: preview
        anchors.fill: parent
        source: previewUrl
        fillMode: Image.PreserveAspectFit
        visible: video.status !== MediaPlayer.Loaded && video.playbackState !== MediaPlayer.PlayingState
    }

    // Video player
    Video {
        id: video
        anchors.fill: parent
        fillMode: VideoOutput.PreserveAspectFit

        onErrorStringChanged: {
            if (errorString) {
                console.log("Video error: " + errorString)
                errorLabel.text = errorString
                errorLabel.visible = true
            }
        }

        onStatusChanged: {
            console.log("Video status: " + status)
            if (status === MediaPlayer.EndOfMedia) {
                video.seek(0)
                video.pause()
                overlayIcons.active = true
                hideTimer.stop()
            }
        }

        onPlaybackStateChanged: {
            switch (playbackState) {
            case MediaPlayer.PlayingState:
                playerIcon.icon.source = "image://theme/icon-m-pause"
                break
            case MediaPlayer.PausedState:
                playerIcon.icon.source = "image://theme/icon-m-play"
                break
            case MediaPlayer.StoppedState:
                playerIcon.icon.source = "image://theme/icon-m-play"
                break
            }
        }

        onPositionChanged: {
            if (status !== MediaPlayer.Loading) {
                playerProgress.indeterminate = false
                playerProgress.maximumValue = duration
                playerProgress.minimumValue = 0
                playerProgress.value = position
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: {
                if (video.playbackState === MediaPlayer.PlayingState) {
                    video.pause()
                    overlayIcons.active = true
                    hideTimer.stop()
                } else {
                    video.play()
                    hideTimer.start()
                }
            }
        }
    }

    // Loading indicator
    BusyIndicator {
        anchors.centerIn: parent
        running: video.status === MediaPlayer.Loading
        size: BusyIndicatorSize.Large
    }

    // Error label
    Label {
        id: errorLabel
        visible: false
        anchors.centerIn: parent
        color: Theme.errorColor
        font.pixelSize: Theme.fontSizeSmall
        wrapMode: Text.Wrap
        width: parent.width - Theme.horizontalPageMargin * 2
        horizontalAlignment: Text.AlignHCenter
    }

    // Overlay controls
    Item {
        id: overlayIcons
        property bool active: true

        enabled: active
        anchors.fill: parent
        opacity: active ? 1.0 : 0.0
        Behavior on opacity { FadeAnimation {} }

        // Close button
        IconButton {
            y: Theme.paddingLarge
            icon.source: "image://theme/icon-m-dismiss"
            onClicked: pageStack.pop()
            anchors {
                right: parent.right
                rightMargin: Theme.horizontalPageMargin
            }
        }

        // Play/pause button
        IconButton {
            id: playerIcon
            icon.source: "image://theme/icon-m-play"
            anchors {
                left: parent.left
                bottom: parent.bottom
                leftMargin: Theme.horizontalPageMargin
                bottomMargin: Theme.horizontalPageMargin
            }
            onClicked: {
                if (video.playbackState === MediaPlayer.PlayingState) {
                    video.pause()
                    hideTimer.stop()
                } else {
                    video.play()
                    hideTimer.start()
                }
            }
        }

        // Progress bar
        ProgressBar {
            id: playerProgress
            indeterminate: true
            anchors {
                verticalCenter: playerIcon.verticalCenter
                left: playerIcon.right
                right: parent.right
                rightMargin: Theme.horizontalPageMargin
                leftMargin: Theme.paddingMedium
            }
        }

        // Alt text button
        Rectangle {
            id: altButton
            visible: altText.length > 0
            color: altPanel.visible ? Theme.highlightColor : Theme.highlightDimmerColor
            opacity: 0.9
            width: altButtonLabel.width + Theme.paddingMedium * 2
            height: altButtonLabel.height + Theme.paddingSmall * 2
            radius: Theme.paddingSmall / 2
            anchors {
                left: parent.left
                leftMargin: Theme.horizontalPageMargin
                bottom: playerIcon.top
                bottomMargin: Theme.paddingMedium
            }

            Label {
                id: altButtonLabel
                text: "ALT"
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
                color: altPanel.visible ? Theme.highlightDimmerColor : Theme.highlightColor
                anchors.centerIn: parent
            }

            MouseArea {
                anchors.fill: parent
                onClicked: altPanel.visible = !altPanel.visible
            }
        }

        // Alt text panel
        Rectangle {
            id: altPanel
            visible: false
            color: Theme.highlightDimmerColor
            opacity: 0.9
            height: Math.min(altTextLabel.paintedHeight + Theme.paddingMedium * 2, parent.height * 0.3)
            radius: Theme.paddingSmall
            anchors {
                left: parent.left
                right: parent.right
                bottom: altButton.top
                bottomMargin: Theme.paddingMedium
                leftMargin: Theme.horizontalPageMargin
                rightMargin: Theme.horizontalPageMargin
            }

            Flickable {
                anchors.fill: parent
                anchors.margins: Theme.paddingMedium
                contentHeight: altTextLabel.paintedHeight
                clip: true

                Label {
                    id: altTextLabel
                    text: altText
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.primaryColor
                    wrapMode: Text.Wrap
                    width: parent.width
                }
            }
        }

        // Auto-hide timer
        Timer {
            id: hideTimer
            running: false
            interval: 3000
            onTriggered: {
                if (video.playbackState === MediaPlayer.PlayingState) {
                    overlayIcons.active = false
                }
            }
        }
    }
}
