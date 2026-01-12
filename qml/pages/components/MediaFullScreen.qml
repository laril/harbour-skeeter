import QtQuick 2.2
import Sailfish.Silica 1.0

Page {
    id: mediaFullScreen

    property string imageUrl: ""
    property string altText: ""

    allowedOrientations: Orientation.All
    backgroundColor: "black"

    SilicaFlickable {
        id: flickable
        anchors.fill: parent
        contentWidth: imageContainer.width
        contentHeight: imageContainer.height

        PullDownMenu {
            MenuItem {
                text: qsTr("Open in Browser")
                onClicked: Qt.openUrlExternally(imageUrl)
            }
            MenuItem {
                text: qsTr("Show Alt Text")
                visible: altText.length > 0
                onClicked: altTextPanel.open = !altTextPanel.open
            }
        }

        Item {
            id: imageContainer
            width: Math.max(fullImage.width * fullImage.scale, flickable.width)
            height: Math.max(fullImage.height * fullImage.scale, flickable.height)

            Image {
                id: fullImage
                anchors.centerIn: parent
                source: imageUrl
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                smooth: true
                cache: true

                property real minScale: Math.min(flickable.width / sourceSize.width, flickable.height / sourceSize.height, 1)
                property real maxScale: 3.0

                width: sourceSize.width
                height: sourceSize.height
                scale: minScale

                BusyIndicator {
                    anchors.centerIn: parent
                    running: fullImage.status === Image.Loading
                    size: BusyIndicatorSize.Large
                }

                PinchArea {
                    anchors.fill: parent
                    pinch.target: fullImage
                    pinch.minimumScale: fullImage.minScale
                    pinch.maximumScale: fullImage.maxScale

                    onPinchFinished: {
                        flickable.returnToBounds()
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: pageStack.pop()
                        onDoubleClicked: {
                            if (fullImage.scale > fullImage.minScale) {
                                fullImage.scale = fullImage.minScale
                            } else {
                                fullImage.scale = fullImage.maxScale * 0.5
                            }
                        }
                    }
                }
            }
        }
    }

    DockedPanel {
        id: altTextPanel
        width: parent.width
        height: altTextLabel.height + Theme.paddingLarge * 2
        dock: Dock.Bottom
        open: false

        Rectangle {
            anchors.fill: parent
            color: Theme.highlightDimmerColor
        }

        Label {
            id: altTextLabel
            anchors {
                left: parent.left
                right: parent.right
                verticalCenter: parent.verticalCenter
                margins: Theme.horizontalPageMargin
            }
            text: altText
            wrapMode: Text.Wrap
            color: Theme.primaryColor
            font.pixelSize: Theme.fontSizeSmall
        }
    }
}
