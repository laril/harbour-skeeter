import QtQuick 2.0
import Sailfish.Silica 1.0
import "../lib/API.js" as Logic
import "./components/"

Page {
    id: searchPage

    property bool debug: false
    property string searchQuery: ""
    property bool isSearching: false

    allowedOrientations: Orientation.All

    ListModel {
        id: resultsModel
    }

    SilicaListView {
        id: resultsList
        anchors.fill: parent
        model: resultsModel

        header: Column {
            width: parent.width

            PageHeader {
                title: qsTr("Search")
            }

            SearchField {
                id: searchField
                width: parent.width
                placeholderText: qsTr("Search users...")
                EnterKey.enabled: text.length > 0
                EnterKey.iconSource: "image://theme/icon-m-enter-accept"
                EnterKey.onClicked: {
                    searchQuery = text
                    performSearch()
                    focus = false
                }

                onTextChanged: {
                    if (text.length === 0) {
                        resultsModel.clear()
                    }
                }
            }
        }

        delegate: BackgroundItem {
            id: userDelegate
            width: parent.width
            height: userRow.height + Theme.paddingMedium * 2

            Row {
                id: userRow
                anchors {
                    left: parent.left
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                    leftMargin: Theme.horizontalPageMargin
                    rightMargin: Theme.horizontalPageMargin
                }
                spacing: Theme.paddingMedium

                Image {
                    id: userAvatar
                    width: Theme.iconSizeMedium
                    height: width
                    source: model.avatar || ""
                    asynchronous: true
                    smooth: true

                    Rectangle {
                        anchors.fill: parent
                        color: Theme.highlightDimmerColor
                        visible: userAvatar.status !== Image.Ready
                        radius: width / 2

                        Icon {
                            anchors.centerIn: parent
                            source: "image://theme/icon-m-contact"
                            width: Theme.iconSizeSmall
                            height: width
                        }
                    }
                }

                Column {
                    width: parent.width - userAvatar.width - followIndicator.width - Theme.paddingMedium * 2
                    anchors.verticalCenter: parent.verticalCenter

                    Label {
                        text: model.display_name || model.handle
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: true
                        color: Theme.highlightColor
                        width: parent.width
                        truncationMode: TruncationMode.Fade
                    }

                    Label {
                        text: "@" + model.handle
                        font.pixelSize: Theme.fontSizeTiny
                        color: Theme.secondaryColor
                        width: parent.width
                        truncationMode: TruncationMode.Fade
                    }

                    Label {
                        visible: model.description && model.description.length > 0
                        text: model.description || ""
                        font.pixelSize: Theme.fontSizeTiny
                        color: Theme.primaryColor
                        width: parent.width
                        maximumLineCount: 2
                        wrapMode: Text.Wrap
                        truncationMode: TruncationMode.Fade
                    }
                }

                // Follow indicator
                Icon {
                    id: followIndicator
                    visible: model.is_following && model.is_following.length > 0
                    source: "image://theme/icon-s-installed"
                    color: Theme.highlightColor
                    width: Theme.iconSizeSmall
                    height: width
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            onClicked: {
                pageStack.push(Qt.resolvedUrl("ProfilePage.qml"), {
                    actor: model.did
                })
            }
        }

        ViewPlaceholder {
            enabled: !isSearching && resultsModel.count === 0 && searchQuery.length > 0
            text: qsTr("No users found")
            hintText: qsTr("Try a different search term")
        }

        ViewPlaceholder {
            enabled: !isSearching && resultsModel.count === 0 && searchQuery.length === 0
            text: qsTr("Search for users")
            hintText: qsTr("Enter a name or handle")
        }

        VerticalScrollDecorator {}
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: isSearching
    }

    WorkerScript {
        id: worker
        source: "../lib/Worker.js"

        onMessage: {
            if (debug) console.log(JSON.stringify(messageObject))

            isSearching = false

            if (messageObject.action === "searchActors") {
                if (messageObject.success) {
                    // Results added to model by worker
                }
            }
        }
    }

    function performSearch() {
        if (searchQuery.length === 0) return

        isSearching = true
        resultsModel.clear()

        worker.sendMessage({
            action: "searchActors",
            params: {
                query: searchQuery,
                limit: 30
            },
            model: resultsModel,
            mode: "prepend",
            conf: Logic.conf
        })
    }
}
