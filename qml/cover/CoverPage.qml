import QtQuick 2.0
import Sailfish.Silica 1.0
import "../lib/API.js" as Logic

CoverBackground {
    id: cover

    Column {
        anchors.centerIn: parent
        spacing: Theme.paddingMedium

        Image {
            anchors.horizontalCenter: parent.horizontalCenter
            source: "image://theme/icon-launcher-default"
            width: Theme.iconSizeLarge
            height: width
            opacity: 0.6
        }

        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "Skeeter"
            font.pixelSize: Theme.fontSizeMedium
            color: Theme.highlightColor
        }

        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: {
                var account = Logic.getActiveAccount()
                if (account && account.handle) {
                    return "@" + account.handle
                }
                return ""
            }
            font.pixelSize: Theme.fontSizeTiny
            color: Theme.secondaryColor
            visible: text.length > 0
        }
    }

    CoverActionList {
        id: coverActions

        CoverAction {
            iconSource: "image://theme/icon-cover-new"
            onTriggered: {
                appWindow.activate()
                pageStack.push(Qt.resolvedUrl("../pages/ComposePage.qml"))
            }
        }

        CoverAction {
            iconSource: "image://theme/icon-cover-refresh"
            onTriggered: {
                appWindow.activate()
            }
        }
    }
}
