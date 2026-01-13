import QtQuick 2.0
import Sailfish.Silica 1.0
import "../lib/API.js" as Logic
import "./components/"

Page {
    id: searchPage

    property bool debug: false
    property string searchQuery: ""
    property bool isSearching: false
    property int searchType: 0  // 0 = users, 1 = posts

    allowedOrientations: Orientation.All

    ListModel {
        id: usersModel
    }

    ListModel {
        id: postsModel
    }

    Column {
        id: headerColumn
        width: parent.width
        z: 1

        PageHeader {
            title: qsTr("Search")
        }

        SearchField {
            id: searchField
            width: parent.width
            placeholderText: searchType === 0 ? qsTr("Search users...") : qsTr("Search posts...")
            EnterKey.enabled: text.length > 0
            EnterKey.iconSource: "image://theme/icon-m-enter-accept"
            EnterKey.onClicked: {
                searchQuery = text
                performSearch()
                focus = false
            }

            onTextChanged: {
                if (text.length === 0) {
                    usersModel.clear()
                    postsModel.clear()
                }
            }
        }

        // Search type tabs
        Row {
            width: parent.width
            height: Theme.itemSizeSmall

            BackgroundItem {
                width: parent.width / 2
                height: parent.height

                Label {
                    anchors.centerIn: parent
                    text: qsTr("Users")
                    color: searchType === 0 ? Theme.highlightColor : Theme.primaryColor
                    font.bold: searchType === 0
                }

                Rectangle {
                    visible: searchType === 0
                    width: parent.width
                    height: 2
                    color: Theme.highlightColor
                    anchors.bottom: parent.bottom
                }

                onClicked: {
                    if (searchType !== 0) {
                        searchType = 0
                        if (searchQuery.length > 0) performSearch()
                    }
                }
            }

            BackgroundItem {
                width: parent.width / 2
                height: parent.height

                Label {
                    anchors.centerIn: parent
                    text: qsTr("Posts")
                    color: searchType === 1 ? Theme.highlightColor : Theme.primaryColor
                    font.bold: searchType === 1
                }

                Rectangle {
                    visible: searchType === 1
                    width: parent.width
                    height: 2
                    color: Theme.highlightColor
                    anchors.bottom: parent.bottom
                }

                onClicked: {
                    if (searchType !== 1) {
                        searchType = 1
                        if (searchQuery.length > 0) performSearch()
                    }
                }
            }
        }
    }

    // Users results list
    SilicaListView {
        id: usersList
        visible: searchType === 0
        anchors {
            top: headerColumn.bottom
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        model: usersModel
        clip: true

        delegate: BackgroundItem {
            id: userDelegate
            width: usersList.width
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
                        text: model.display_name || model.handle || ""
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: true
                        color: Theme.highlightColor
                        width: parent.width
                        truncationMode: TruncationMode.Fade
                    }

                    Label {
                        text: "@" + (model.handle || "")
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
            enabled: !isSearching && usersModel.count === 0 && searchQuery.length > 0
            text: qsTr("No users found")
            hintText: qsTr("Try a different search term")
        }

        ViewPlaceholder {
            enabled: !isSearching && usersModel.count === 0 && searchQuery.length === 0
            text: qsTr("Search for users")
            hintText: qsTr("Enter a name or handle")
        }

        VerticalScrollDecorator {}
    }

    // Posts results list
    SilicaListView {
        id: postsList
        visible: searchType === 1
        anchors {
            top: headerColumn.bottom
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        model: postsModel
        clip: true

        delegate: VisualContainer {
            width: postsList.width
        }

        ViewPlaceholder {
            enabled: !isSearching && postsModel.count === 0 && searchQuery.length > 0
            text: qsTr("No posts found")
            hintText: qsTr("Try a different search term")
        }

        ViewPlaceholder {
            enabled: !isSearching && postsModel.count === 0 && searchQuery.length === 0
            text: qsTr("Search for posts")
            hintText: qsTr("Enter a search term")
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

            if (messageObject.action === "searchActors" || messageObject.action === "searchPosts") {
                if (messageObject.success) {
                    // Results added to model by worker
                }
            }
        }
    }

    function performSearch() {
        if (searchQuery.length === 0) return

        isSearching = true

        if (searchType === 0) {
            usersModel.clear()
            worker.sendMessage({
                action: "searchActors",
                params: {
                    query: searchQuery,
                    limit: 30
                },
                model: usersModel,
                mode: "prepend",
                conf: Logic.conf
            })
        } else {
            postsModel.clear()
            worker.sendMessage({
                action: "searchPosts",
                params: {
                    query: searchQuery,
                    limit: 30
                },
                model: postsModel,
                mode: "prepend",
                conf: Logic.conf
            })
        }
    }
}
