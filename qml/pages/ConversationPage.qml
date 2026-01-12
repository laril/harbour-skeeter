import QtQuick 2.0
import Sailfish.Silica 1.0
import "../lib/API.js" as Logic
import "./components/"

Page {
    id: conversationPage

    property bool debug: false
    property string postUri: ""
    property int mainPostIndex: 0
    property bool isLoading: true

    allowedOrientations: Orientation.All

    ListModel {
        id: threadModel
    }

    SilicaListView {
        id: threadList
        anchors.fill: parent
        model: threadModel

        header: PageHeader {
            title: qsTr("Thread")
        }

        delegate: BackgroundItem {
            id: threadDelegate
            width: parent.width
            height: contentColumn.height + Theme.paddingLarge

            // Highlight the main post
            Rectangle {
                visible: model.is_main_post === true
                anchors.fill: parent
                color: Theme.highlightBackgroundColor
                opacity: 0.15
            }

            // Reply indicator line (only for replies, not parent posts)
            Rectangle {
                visible: typeof model.thread_depth !== "undefined" && model.thread_depth > 0 && model.is_main_post !== true
                width: 2
                height: parent.height
                anchors.left: parent.left
                anchors.leftMargin: Theme.horizontalPageMargin
                color: Theme.secondaryHighlightColor
                opacity: 0.5
            }

            Column {
                id: contentColumn
                width: parent.width
                spacing: Theme.paddingSmall
                anchors.top: parent.top
                anchors.topMargin: Theme.paddingSmall

                Row {
                    width: parent.width
                    spacing: Theme.paddingMedium

                    Item { width: Theme.horizontalPageMargin; height: 1 }

                    Image {
                        id: avatar
                        width: Theme.iconSizeMedium
                        height: width
                        source: model.author_avatar || ""
                        asynchronous: true
                        smooth: true
                        cache: true

                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                pageStack.push(Qt.resolvedUrl("ProfilePage.qml"), {
                                    actor: model.author_did
                                })
                            }
                        }
                    }

                    Column {
                        width: parent.width - avatar.width - Theme.horizontalPageMargin * 2 - Theme.paddingMedium
                        spacing: Theme.paddingSmall

                        // Author header
                        Item {
                            width: parent.width
                            height: authorName.height

                            Label {
                                id: authorName
                                text: model.author_display_name || model.author_handle || ""
                                font.pixelSize: Theme.fontSizeSmall
                                font.bold: true
                                color: Theme.highlightColor
                                truncationMode: TruncationMode.Fade
                                width: parent.width * 0.6
                            }

                            Label {
                                anchors.left: authorName.right
                                anchors.leftMargin: Theme.paddingSmall
                                text: "@" + (model.author_handle || "")
                                font.pixelSize: Theme.fontSizeTiny
                                color: Theme.secondaryColor
                                truncationMode: TruncationMode.Fade
                            }

                            Label {
                                anchors.right: parent.right
                                text: formatTime(model.created_at)
                                font.pixelSize: Theme.fontSizeTiny
                                color: Theme.secondaryColor
                            }
                        }

                        // Content
                        Label {
                            width: parent.width
                            text: model.content || model.text || ""
                            textFormat: Text.RichText
                            wrapMode: Text.Wrap
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.primaryColor
                            linkColor: Theme.highlightColor

                            onLinkActivated: {
                                Qt.openUrlExternally(link)
                            }
                        }

                        // Media
                        MediaBlock {
                            visible: model.attachments && model.attachments.count > 0
                            width: parent.width
                            attachments: model.attachments || []
                        }

                        // Interaction buttons
                        Row {
                            width: parent.width
                            spacing: Theme.paddingLarge

                            Row {
                                spacing: Theme.paddingSmall

                                IconButton {
                                    icon.source: "image://theme/icon-s-chat"
                                    icon.color: Theme.secondaryColor
                                    width: Theme.iconSizeSmall
                                    height: width
                                    onClicked: {
                                        pageStack.push(Qt.resolvedUrl("ComposePage.qml"), {
                                            replyTo: {
                                                uri: model.uri,
                                                cid: model.cid,
                                                author: model.author_handle,
                                                text: model.text
                                            }
                                        })
                                    }
                                }

                                Label {
                                    text: model.reply_count > 0 ? model.reply_count : ""
                                    font.pixelSize: Theme.fontSizeTiny
                                    color: Theme.secondaryColor
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            Row {
                                spacing: Theme.paddingSmall

                                IconButton {
                                    icon.source: "image://theme/icon-s-retweet"
                                    icon.color: model.is_reposted ? Theme.highlightColor : Theme.secondaryColor
                                    width: Theme.iconSizeSmall
                                    height: width
                                }

                                Label {
                                    text: model.repost_count > 0 ? model.repost_count : ""
                                    font.pixelSize: Theme.fontSizeTiny
                                    color: model.is_reposted ? Theme.highlightColor : Theme.secondaryColor
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            Row {
                                spacing: Theme.paddingSmall

                                IconButton {
                                    icon.source: model.is_liked ? "image://theme/icon-s-favorite" : "image://theme/icon-s-like"
                                    icon.color: model.is_liked ? Theme.errorColor : Theme.secondaryColor
                                    width: Theme.iconSizeSmall
                                    height: width
                                }

                                Label {
                                    text: model.like_count > 0 ? model.like_count : ""
                                    font.pixelSize: Theme.fontSizeTiny
                                    color: model.is_liked ? Theme.errorColor : Theme.secondaryColor
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                        }
                    }

                    Item { width: Theme.horizontalPageMargin; height: 1 }
                }
            }
        }

        VerticalScrollDecorator {}

        ViewPlaceholder {
            enabled: !isLoading && threadModel.count === 0
            text: qsTr("Thread not found")
        }
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: isLoading
    }

    WorkerScript {
        id: worker
        source: "../lib/Worker.js"

        onMessage: {
            if (debug) console.log(JSON.stringify(messageObject))

            isLoading = false

            if (messageObject.success) {
                mainPostIndex = messageObject.mainPostIndex || 0

                // Scroll to main post after a brief delay
                scrollTimer.start()
            }
        }
    }

    Timer {
        id: scrollTimer
        interval: 100
        onTriggered: {
            if (mainPostIndex > 0 && mainPostIndex < threadModel.count) {
                threadList.positionViewAtIndex(mainPostIndex, ListView.Center)
            }
        }
    }

    Component.onCompleted: {
        if (postUri) {
            loadThread()
        }
    }

    function loadThread() {
        isLoading = true

        worker.sendMessage({
            action: "getPostThread",
            params: {
                uri: postUri,
                depth: 10
            },
            model: threadModel,
            conf: Logic.conf
        })
    }

    function formatTime(date) {
        if (!date) return ""
        var now = new Date()
        var d = new Date(date)
        var diff = (now - d) / 1000

        if (diff < 60) return qsTr("now")
        if (diff < 3600) return Math.floor(diff / 60) + "m"
        if (diff < 86400) return Math.floor(diff / 3600) + "h"
        if (diff < 604800) return Math.floor(diff / 86400) + "d"

        return Qt.formatDate(d, "MMM d")
    }
}
