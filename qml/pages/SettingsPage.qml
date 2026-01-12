import QtQuick 2.0
import Sailfish.Silica 1.0
import "../lib/API.js" as Logic

Page {
    id: settingsPage

    allowedOrientations: Orientation.All

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height

        Column {
            id: column
            width: parent.width

            PageHeader {
                title: qsTr("Settings")
            }

            SectionHeader {
                text: qsTr("Display")
            }

            // Font size control
            Item {
                width: parent.width
                height: fontSizeColumn.height + Theme.paddingLarge

                Column {
                    id: fontSizeColumn
                    width: parent.width
                    spacing: Theme.paddingSmall

                    Row {
                        x: Theme.horizontalPageMargin
                        width: parent.width - Theme.horizontalPageMargin * 2
                        spacing: Theme.paddingMedium

                        Icon {
                            source: "image://theme/icon-m-font-size"
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Label {
                            text: qsTr("Font Size")
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Label {
                            text: Math.round(appWindow.fontScale * 100) + "%"
                            color: Theme.highlightColor
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    Slider {
                        id: fontSizeSlider
                        width: parent.width
                        minimumValue: 0.7
                        maximumValue: 1.5
                        value: appWindow.fontScale
                        stepSize: 0.1
                        onValueChanged: {
                            appWindow.fontScale = value
                            Logic.conf['fontScale'] = value
                        }
                    }

                    Label {
                        x: Theme.horizontalPageMargin
                        text: qsTr("Sample text at current size")
                        font.pixelSize: Theme.fontSizeSmall * appWindow.fontScale
                        color: Theme.secondaryColor
                    }
                }
            }

            // Reader mode toggle
            TextSwitch {
                id: readerModeSwitch
                text: qsTr("Open Links in Reader Mode")
                description: qsTr("Display articles in a clean reading view")
                checked: appWindow.openLinksInReader
                onCheckedChanged: {
                    appWindow.openLinksInReader = checked
                    Logic.conf['openLinksInReader'] = checked
                }
            }

            SectionHeader {
                text: qsTr("Account")
            }

            Item {
                width: parent.width
                height: accountInfo.height + Theme.paddingLarge * 2

                Column {
                    id: accountInfo
                    anchors {
                        left: parent.left
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                        margins: Theme.horizontalPageMargin
                    }
                    spacing: Theme.paddingSmall

                    Label {
                        text: {
                            var account = Logic.getActiveAccount()
                            return account && account.handle ? ("@" + account.handle) : qsTr("Not logged in")
                        }
                        font.pixelSize: Theme.fontSizeMedium
                        color: Theme.highlightColor
                    }

                    Label {
                        text: {
                            var account = Logic.getActiveAccount()
                            return account && account.service ? account.service : ""
                        }
                        font.pixelSize: Theme.fontSizeTiny
                        color: Theme.secondaryColor
                        visible: text.length > 0
                    }
                }
            }

            Button {
                text: qsTr("Logout")
                anchors.horizontalCenter: parent.horizontalCenter
                onClicked: {
                    remorse.execute(qsTr("Logging out"), function() {
                        Logic.clearSession()
                        pageStack.clear()
                        pageStack.push(Qt.resolvedUrl("LoginPage.qml"))
                    })
                }
            }

            SectionHeader {
                text: qsTr("About")
            }

            Item {
                width: parent.width
                height: aboutColumn.height + Theme.paddingLarge * 2

                Column {
                    id: aboutColumn
                    anchors {
                        left: parent.left
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                        margins: Theme.horizontalPageMargin
                    }
                    spacing: Theme.paddingSmall

                    Label {
                        text: "Harbour Skeeter"
                        font.pixelSize: Theme.fontSizeLarge
                        color: Theme.highlightColor
                    }

                    Label {
                        text: qsTr("A Bluesky client for Sailfish OS")
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.primaryColor
                    }

                    Label {
                        text: qsTr("Version: 0.1.0 (MVP)")
                        font.pixelSize: Theme.fontSizeTiny
                        color: Theme.secondaryColor
                    }
                }
            }

            Button {
                text: qsTr("Source Code")
                anchors.horizontalCenter: parent.horizontalCenter
                onClicked: {
                    Qt.openUrlExternally("https://github.com/user/harbour-skeeter")
                }
            }
        }
    }

    RemorsePopup { id: remorse }
}
