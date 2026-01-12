import QtQuick 2.2
import Sailfish.Silica 1.0

Item {
    id: mediaBlock

    property var attachments: []
    property int imageCount: {
        if (!attachments) return 0
        if (typeof attachments.count !== "undefined") return attachments.count
        if (typeof attachments.length !== "undefined") return attachments.length
        return 0
    }

    visible: imageCount > 0
    width: parent.width
    height: visible ? gridContainer.height : 0

    Grid {
        id: gridContainer
        width: parent.width
        columns: imageCount === 1 ? 1 : 2
        spacing: Theme.paddingSmall

        Repeater {
            model: attachments

            delegate: Item {
                // Access properties via model for ListModel items
                property string imgUrl: model.url || ""
                property string previewUrl: model.preview_url || ""
                property string altText: model.description || ""

                width: imageCount === 1 ? gridContainer.width : (gridContainer.width - Theme.paddingSmall) / 2
                height: imageCount === 1 ? width * 0.6 : width

                Image {
                    id: mediaImage
                    anchors.fill: parent
                    source: previewUrl || imgUrl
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
                            pageStack.push(Qt.resolvedUrl("MediaFullScreen.qml"), {
                                imageUrl: imgUrl || previewUrl,
                                altText: altText
                            })
                        }
                    }
                }
            }
        }
    }
}
