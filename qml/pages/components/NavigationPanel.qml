import QtQuick 2.0
import Sailfish.Silica 1.0

Item {
    id: navigationPanel

    property bool isPortrait: true
    property int currentIndex: 0

    signal slideshowShow(int vIndex)
    signal scrollToTop(int vIndex)

    width: parent.width
    height: parent.height

    Row {
        id: tabRow
        anchors.fill: parent
        visible: isPortrait

        Repeater {
            model: ListModel {
                ListElement { name: "home"; icon: "image://theme/icon-m-home" }
                ListElement { name: "discover"; icon: "image://theme/icon-m-levels" }
                ListElement { name: "notifications"; icon: "image://theme/icon-m-alarm" }
            }

            delegate: Item {
                width: tabRow.width / 3
                height: Theme.itemSizeLarge

                IconButton {
                    anchors.centerIn: parent
                    icon.source: model.icon
                    icon.color: currentIndex === index ? Theme.highlightColor : Theme.primaryColor

                    onClicked: {
                        if (currentIndex === index) {
                            scrollToTop(index)
                        } else {
                            slideshowShow(index)
                        }
                    }
                }
            }
        }
    }

    Column {
        id: tabColumn
        anchors.fill: parent
        visible: !isPortrait

        Repeater {
            model: ListModel {
                ListElement { name: "home"; icon: "image://theme/icon-m-home" }
                ListElement { name: "discover"; icon: "image://theme/icon-m-levels" }
                ListElement { name: "notifications"; icon: "image://theme/icon-m-alarm" }
            }

            delegate: Item {
                width: Theme.itemSizeLarge
                height: tabColumn.height / 3

                IconButton {
                    anchors.centerIn: parent
                    icon.source: model.icon
                    icon.color: currentIndex === index ? Theme.highlightColor : Theme.primaryColor

                    onClicked: {
                        if (currentIndex === index) {
                            scrollToTop(index)
                        } else {
                            slideshowShow(index)
                        }
                    }
                }
            }
        }
    }

    function slideshowIndexChanged(index) {
        currentIndex = index
    }

    function navigateTo(name) {
        var nameToIndex = { "home": 0, "discover": 1, "notifications": 2 }
        if (nameToIndex[name] !== undefined) {
            slideshowShow(nameToIndex[name])
        }
    }
}
