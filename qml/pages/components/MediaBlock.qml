import QtQuick 2.2
import Sailfish.Silica 1.0

Item {
    id: mediaBlock

    property var attachments: []
    property int mediaCount: {
        if (!attachments) return 0
        if (typeof attachments.count !== "undefined") return attachments.count
        if (typeof attachments.length !== "undefined") return attachments.length
        return 0
    }

    visible: mediaCount > 0
    width: parent.width
    height: visible ? gridContainer.height : 0

    Grid {
        id: gridContainer
        width: parent.width
        columns: mediaCount === 1 ? 1 : 2
        spacing: Theme.paddingSmall

        Repeater {
            model: attachments

            delegate: Item {
                // Access properties via model for ListModel items
                property string mediaUrl: model.url || ""
                property string previewUrl: model.preview_url || ""
                property string altText: model.description || ""
                property string mediaType: model.type || "image"
                property bool isVideo: mediaType === "video"
                property real aspectRatio: model.aspect_ratio || 1.78

                width: mediaCount === 1 ? gridContainer.width : (gridContainer.width - Theme.paddingSmall) / 2
                // Use fixed landscape aspect ratio for preview thumbnails (videos show full aspect on click)
                height: mediaCount === 1 ? width / 1.67 : width

                Image {
                    id: mediaImage
                    anchors.fill: parent
                    source: previewUrl || mediaUrl
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    smooth: true
                    cache: true
                    clip: true

                    BusyIndicator {
                        anchors.centerIn: parent
                        running: mediaImage.status === Image.Loading
                        size: BusyIndicatorSize.Small
                    }

                    Rectangle {
                        anchors.fill: parent
                        color: Theme.highlightDimmerColor
                        visible: mediaImage.status === Image.Error
                    }

                    // Video play button overlay
                    Rectangle {
                        visible: isVideo
                        anchors.centerIn: parent
                        width: Theme.iconSizeLarge
                        height: width
                        radius: width / 2
                        color: Theme.highlightDimmerColor
                        opacity: 0.8

                        Icon {
                            anchors.centerIn: parent
                            source: "image://theme/icon-m-play"
                            color: Theme.primaryColor
                        }
                    }

                    // Alt text indicator
                    Rectangle {
                        visible: altText.length > 0
                        anchors {
                            left: parent.left
                            bottom: parent.bottom
                            margins: Theme.paddingSmall
                        }
                        width: altLabel.width + Theme.paddingSmall * 2
                        height: altLabel.height + Theme.paddingSmall
                        color: Theme.highlightDimmerColor
                        opacity: 0.8
                        radius: Theme.paddingSmall / 2

                        Label {
                            id: altLabel
                            anchors.centerIn: parent
                            text: "ALT"
                            font.pixelSize: Theme.fontSizeTiny
                            font.bold: true
                            color: Theme.primaryColor
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            if (isVideo) {
                                pageStack.push(Qt.resolvedUrl("VideoPlayer.qml"), {
                                    videoUrl: mediaUrl,
                                    previewUrl: previewUrl,
                                    altText: altText
                                })
                            } else {
                                pageStack.push(Qt.resolvedUrl("MediaFullScreen.qml"), {
                                    imageUrl: mediaUrl || previewUrl,
                                    altText: altText
                                })
                            }
                        }
                    }
                }
            }
        }
    }
}
