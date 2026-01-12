import QtQuick 2.2
import Sailfish.Silica 1.0
import "../../lib/API.js" as Logic

BackgroundItem {
    id: notificationItem

    property bool debug: false

    // Guard against null model during destruction
    height: model ? contentColumn.height + Theme.paddingMedium * 2 : 0
    visible: model !== null

    Column {
        id: contentColumn
        width: parent.width
        spacing: Theme.paddingSmall
        anchors {
            top: parent.top
            topMargin: Theme.paddingMedium
        }

        // Notification header row (icon + who did what)
        Row {
            width: parent.width - Theme.horizontalPageMargin * 2
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Theme.paddingMedium

            // Notification type icon
            Icon {
                id: notifIcon
                width: Theme.iconSizeMedium
                height: width
                source: {
                    if (!model) return ""
                    switch (model.type) {
                    case "like": return "image://theme/icon-m-favorite"
                    case "repost": return "image://theme/icon-m-share"
                    case "follow": return "image://theme/icon-m-contact"
                    case "mention":
                    case "reply": return "image://theme/icon-m-chat"
                    case "quote": return "image://theme/icon-m-edit"
                    default: return "image://theme/icon-m-notifications"
                    }
                }
                color: {
                    if (!model) return Theme.secondaryColor
                    switch (model.type) {
                    case "like": return "#F91880"  // Pink for likes
                    case "repost": return "#17BF63"  // Green for reposts
                    case "follow": return "#1DA1F2"  // Blue for follows
                    default: return Theme.highlightColor
                    }
                }
            }

            Column {
                width: parent.width - notifIcon.width - Theme.paddingMedium
                spacing: Theme.paddingSmall

                // Author info and action
                Row {
                    width: parent.width
                    spacing: Theme.paddingSmall

                    // Stacked avatars for grouped notifications
                    Item {
                        id: avatarStack
                        property var additionalAuthors: {
                            if (model && typeof model.is_grouped === "boolean" && model.is_grouped &&
                                typeof model.additional_authors_json === "string" && model.additional_authors_json.length > 2) {
                                try {
                                    var parsed = JSON.parse(model.additional_authors_json)
                                    // Check if it's array-like (has numeric length)
                                    return (parsed && typeof parsed.length === "number") ? parsed : []
                                } catch (e) {
                                    return []
                                }
                            }
                            return []
                        }
                        property int extraCount: (additionalAuthors && typeof additionalAuthors.length === "number") ? Math.min(additionalAuthors.length, 2) : 0

                        width: Theme.iconSizeSmall + extraCount * Theme.iconSizeSmall * 0.6
                        height: Theme.iconSizeSmall

                        // Primary avatar
                        Image {
                            id: authorAvatar
                            width: Theme.iconSizeSmall
                            height: width
                            source: model && typeof model.author_avatar === "string" ? model.author_avatar : ""
                            asynchronous: true
                            visible: source !== ""
                            z: 3

                            MouseArea {
                                anchors.fill: parent
                                onClicked: {
                                    if (model && model.author_did) {
                                        pageStack.push(Qt.resolvedUrl("../ProfilePage.qml"), {
                                            actor: model.author_did
                                        })
                                    }
                                }
                            }
                        }

                        // Additional avatars (stacked)
                        Repeater {
                            id: extraAvatarsRepeater
                            model: avatarStack.extraCount

                            Image {
                                x: (index + 1) * Theme.iconSizeSmall * 0.6
                                width: Theme.iconSizeSmall
                                height: width
                                source: {
                                    var authors = avatarStack.additionalAuthors
                                    if (authors && typeof authors.length === "number" && index < authors.length && authors[index]) {
                                        return typeof authors[index].avatar === "string" ? authors[index].avatar : ""
                                    }
                                    return ""
                                }
                                asynchronous: true
                                visible: source !== ""
                                z: 2 - index
                            }
                        }
                    }

                    // Action description
                    Label {
                        width: parent.width - avatarStack.width - timeLabel.width - Theme.paddingSmall * 2
                        text: {
                            if (!model) return ""
                            var name = model.author_display_name || model.author_handle || ""
                            var othersCount = model.is_grouped && model.group_count > 1 ? model.group_count - 1 : 0

                            if (othersCount > 0) {
                                // Grouped notification
                                switch (model.type) {
                                case "like": return qsTr("%1 and %n other(s) liked your post", "", othersCount).arg(name)
                                case "repost": return qsTr("%1 and %n other(s) reposted your post", "", othersCount).arg(name)
                                default: return name
                                }
                            } else {
                                // Single notification
                                switch (model.type) {
                                case "like": return qsTr("%1 liked your post").arg(name)
                                case "repost": return qsTr("%1 reposted your post").arg(name)
                                case "follow": return qsTr("%1 followed you").arg(name)
                                case "mention": return qsTr("%1 mentioned you").arg(name)
                                case "reply": return qsTr("%1 replied to you").arg(name)
                                case "quote": return qsTr("%1 quoted you").arg(name)
                                default: return name
                                }
                            }
                        }
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.primaryColor
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                    }

                    // Time
                    Label {
                        id: timeLabel
                        text: model && model.created_at ? formatTime(model.created_at) : ""
                        font.pixelSize: Theme.fontSizeTiny
                        color: Theme.secondaryColor
                    }
                }

                // Content preview (for replies, mentions, quotes)
                Label {
                    visible: model && (model.type === "reply" || model.type === "mention" || model.type === "quote") && model.content
                    width: parent.width
                    text: model ? (model.content || model.subject_text || "") : ""
                    textFormat: Text.RichText
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.primaryColor
                    wrapMode: Text.Wrap
                    maximumLineCount: 4
                    linkColor: Theme.highlightColor

                    onLinkActivated: {
                        Qt.openUrlExternally(link)
                    }
                }

                // Subject post preview (for likes, reposts)
                Item {
                    visible: model && (model.type === "like" || model.type === "repost") && typeof model.subject_text === "string" && model.subject_text.length > 0
                    width: parent.width
                    height: visible ? subjectPreview.height + Theme.paddingSmall : 0

                    Rectangle {
                        anchors.fill: parent
                        color: Theme.highlightBackgroundColor
                        opacity: 0.1
                        radius: Theme.paddingSmall / 2
                    }

                    Label {
                        id: subjectPreview
                        anchors {
                            left: parent.left
                            right: parent.right
                            top: parent.top
                            margins: Theme.paddingSmall
                        }
                        text: model ? (model.subject_text || "") : ""
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.secondaryColor
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                    }
                }

                // Follow action (for follow notifications)
                Item {
                    visible: model && model.type === "follow"
                    width: parent.width
                    height: visible ? Theme.itemSizeExtraSmall : 0

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "@" + (model ? (model.author_handle || "") : "")
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.secondaryHighlightColor

                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                if (model && model.author_did) {
                                    pageStack.push(Qt.resolvedUrl("../ProfilePage.qml"), {
                                        actor: model.author_did
                                    })
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Unread indicator
    Rectangle {
        visible: model && model.is_read === false
        width: 4
        height: parent.height
        color: Theme.highlightColor
        anchors {
            left: parent.left
            top: parent.top
            bottom: parent.bottom
        }
    }

    onClicked: {
        if (!model) return

        // Navigate based on notification type
        if (model.type === "follow") {
            pageStack.push(Qt.resolvedUrl("../ProfilePage.qml"), {
                actor: model.author_did
            })
        } else if (model.subject_uri) {
            // For likes, reposts, go to the subject post
            pageStack.push(Qt.resolvedUrl("../ConversationPage.qml"), {
                postUri: model.subject_uri
            })
        } else if (model.uri) {
            // For replies, mentions, quotes, go to the notification post
            pageStack.push(Qt.resolvedUrl("../ConversationPage.qml"), {
                postUri: model.uri
            })
        }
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
