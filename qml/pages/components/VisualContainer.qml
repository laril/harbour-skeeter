import QtQuick 2.2
import Sailfish.Silica 1.0
import "../../lib/API.js" as Logic

BackgroundItem {
    id: delegate

    property bool debug: false
    property int charLimit: 300

    // Guard against null model during destruction
    visible: model !== null && !isCollapsed

    // Thread continuation: hide avatar/author for posts after the first in a thread
    property bool isThreadContinuation: model && typeof model.thread_position === "number" && model.thread_position > 1
    property bool isInThread: model && typeof model.thread_total === "number" && model.thread_total > 1
    property bool isThreadEnd: model && typeof model.is_thread_end === "boolean" && model.is_thread_end
    // Thread collapsing: hide middle posts in long threads
    property bool isCollapsed: model && typeof model.is_collapsed === "boolean" && model.is_collapsed
    property int collapsedCount: model && typeof model.collapsed_count === "number" ? model.collapsed_count : 0

    // Local state for like/repost (model updates don't trigger UI bindings)
    property int localLikeCount: model ? (model.like_count || 0) : 0
    property int localRepostCount: model ? (model.repost_count || 0) : 0
    property string localIsLiked: model ? (model.is_liked || "") : ""
    property string localIsReposted: model ? (model.is_reposted || "") : ""

    signal send(string notice)
    signal navigateTo(string link)

    RemorseItem { id: remorseDelete }

    height: {
        // Guard against null model during destruction
        if (!model || model === null) return 0
        // Collapsed posts are hidden (height 0)
        if (isCollapsed) return 0
        // Thread continuation posts: minimal spacing
        // Thread end posts: extra spacing to separate from next item
        // Regular posts: normal spacing
        var bottomPadding = isThreadContinuation ? Theme.paddingSmall :
                           (isThreadEnd ? Theme.paddingLarge * 1.5 : Theme.paddingLarge)
        // Add space for "X more posts" indicator if needed
        var collapsedIndicatorHeight = collapsedCount > 0 ? Theme.itemSizeSmall : 0
        return contentColumn.height + bottomPadding + mnu.height + collapsedIndicatorHeight
    }

    Column {
        id: contentColumn
        visible: !isCollapsed
        width: parent.width
        spacing: Theme.paddingSmall

        // Repost indicator
        Row {
            id: repostIndicator
            visible: model && model.type === "repost" && typeof model.repost_by_handle === "string" && model.repost_by_handle.length > 0
            anchors {
                left: parent.left
                leftMargin: Theme.horizontalPageMargin + Theme.iconSizeMedium + Theme.paddingMedium
            }
            spacing: Theme.paddingSmall

            Icon {
                source: "image://theme/icon-s-retweet"
                width: Theme.iconSizeExtraSmall
                height: width
                color: Theme.secondaryColor
            }

            Label {
                text: model ? qsTr("Reposted by %1").arg(model.repost_by_display_name || model.repost_by_handle || "") : ""
                font.pixelSize: Theme.fontSizeTiny
                color: Theme.secondaryColor
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        // Notification type indicator (for notifications list)
        Item {
            id: notificationIndicator
            visible: model && (model.type === "like" || model.type === "follow" || model.type === "quote")
            width: parent.width
            height: visible ? Theme.itemSizeExtraSmall : 0

            Row {
                anchors {
                    left: parent.left
                    leftMargin: Theme.horizontalPageMargin + Theme.iconSizeMedium + Theme.paddingMedium
                    verticalCenter: parent.verticalCenter
                }
                spacing: Theme.paddingSmall

                Icon {
                    source: {
                        if (!model) return ""
                        if (model.type === "like") return "image://theme/icon-s-favorite"
                        if (model.type === "follow") return "image://theme/icon-s-certificates"
                        if (model.type === "quote") return "image://theme/icon-s-edit"
                        return ""
                    }
                    width: Theme.iconSizeExtraSmall
                    height: width
                    color: Theme.secondaryColor
                }

                Label {
                    text: {
                        if (!model) return ""
                        var name = model.author_display_name || model.author_handle || ""
                        if (model.type === "like") return qsTr("%1 liked your post").arg(name)
                        if (model.type === "follow") return qsTr("%1 followed you").arg(name)
                        if (model.type === "quote") return qsTr("%1 quoted you").arg(name)
                        return ""
                    }
                    font.pixelSize: Theme.fontSizeTiny
                    color: Theme.secondaryColor
                }
            }
        }

        // Thread position indicator (only on first post of thread)
        Row {
            id: threadIndicator
            visible: isInThread && !isThreadContinuation
            anchors {
                left: parent.left
                leftMargin: Theme.horizontalPageMargin + Theme.iconSizeMedium + Theme.paddingMedium
            }
            spacing: Theme.paddingSmall

            Icon {
                source: "image://theme/icon-s-task"
                width: Theme.iconSizeExtraSmall
                height: width
                color: Theme.highlightColor
            }

            Label {
                text: model ? qsTr("Thread (%1 posts)").arg(model.thread_total || 1) : ""
                font.pixelSize: Theme.fontSizeTiny
                color: Theme.highlightColor
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        // Main post content row
        Row {
            id: mainRow
            width: parent.width
            spacing: Theme.paddingMedium

            Item { width: Theme.horizontalPageMargin; height: 1 }

            // For thread continuation: show reply arrow instead of avatar
            Item {
                id: avatarContainer
                width: Theme.iconSizeMedium
                height: isThreadContinuation ? replyArrow.height : avatar.height

                // Reply arrow for thread continuation posts
                Icon {
                    id: replyArrow
                    visible: isThreadContinuation
                    source: "image://theme/icon-s-repost"  // Curved arrow
                    width: Theme.iconSizeSmall
                    height: width
                    color: Theme.secondaryHighlightColor
                    anchors {
                        right: parent.right
                        top: parent.top
                    }
                }

                // Avatar (hidden for thread continuation posts)
                Image {
                    id: avatar
                    visible: !isThreadContinuation
                    width: Theme.iconSizeMedium
                    height: visible ? width : 0
                    source: model && model.author_avatar ? model.author_avatar : ""
                    asynchronous: true
                    smooth: true
                    cache: true
                    sourceSize.width: width * 2
                    sourceSize.height: height * 2

                    onStatusChanged: {
                        if (status === Image.Error)
                            source = "image://theme/icon-m-contact"
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            pageStack.push(Qt.resolvedUrl("../ProfilePage.qml"), {
                                actor: model.author_did
                            })
                        }
                    }
                }
            }

            // Content column
            Column {
                id: postContent
                width: parent.width - avatar.width - Theme.horizontalPageMargin * 2 - Theme.paddingMedium
                spacing: Theme.paddingSmall

                // Author header (hidden for thread continuation posts)
                Item {
                    visible: !isThreadContinuation
                    width: parent.width
                    height: visible ? authorRow.height : 0

                    Row {
                        id: authorRow
                        width: parent.width - timeLabel.width - Theme.paddingSmall
                        spacing: Theme.paddingSmall
                        clip: true

                        Label {
                            id: authorName
                            text: model ? (model.author_display_name || model.author_handle || "") : ""
                            font.pixelSize: Theme.fontSizeSmall
                            font.bold: true
                            color: Theme.highlightColor
                            truncationMode: TruncationMode.Fade
                        }

                        Label {
                            text: model ? ("@" + (model.author_handle || "")) : ""
                            font.pixelSize: Theme.fontSizeTiny
                            color: Theme.secondaryColor
                            truncationMode: TruncationMode.Fade
                            anchors.baseline: authorName.baseline
                        }
                    }

                    Label {
                        id: timeLabel
                        anchors.right: parent.right
                        anchors.verticalCenter: authorRow.verticalCenter
                        text: model && model.created_at ? formatTime(model.created_at) : ""
                        font.pixelSize: Theme.fontSizeTiny
                        color: Theme.secondaryColor
                    }
                }

                // Reply indicator (hidden for thread posts since it's always a self-reply)
                Row {
                    visible: !isInThread && model && typeof model.reply_parent_author_handle === "string" && model.reply_parent_author_handle.length > 0
                    spacing: Theme.paddingSmall

                    Icon {
                        source: "image://theme/icon-s-repost"
                        width: Theme.iconSizeExtraSmall
                        height: width
                        color: Theme.secondaryColor
                    }

                    Label {
                        text: qsTr("replying to @%1").arg(model ? (model.reply_parent_author_handle || "") : "")
                        font.pixelSize: Theme.fontSizeTiny
                        color: Theme.secondaryColor
                    }
                }

                // Post content
                Label {
                    id: contentLabel
                    width: parent.width
                    text: model ? (model.content || model.text || "") : ""
                    textFormat: Text.RichText
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeSmall * appWindow.fontScale
                    color: Theme.primaryColor
                    linkColor: Theme.highlightColor

                    onLinkActivated: {
                        if (appWindow.openLinksInReader && link.indexOf("http") === 0) {
                            pageStack.push(Qt.resolvedUrl("../ReaderPage.qml"), { articleUrl: link })
                        } else if (typeof mainPage !== "undefined" && mainPage.onLinkActivated) {
                            mainPage.onLinkActivated(link)
                        } else {
                            Qt.openUrlExternally(link)
                        }
                    }
                }

                // Media attachments
                MediaBlock {
                    id: mediaBlock
                    visible: model && model.attachments && model.attachments.count > 0
                    width: parent.width
                    attachments: model && model.attachments ? model.attachments : []
                }

                // Link preview card
                Item {
                    id: linkPreview
                    visible: model && typeof model.card_url === "string" && model.card_url.length > 0
                    width: parent.width
                    height: visible ? Theme.itemSizeLarge : 0

                    Rectangle {
                        anchors.fill: parent
                        color: Theme.highlightBackgroundColor
                        opacity: 0.2
                        radius: Theme.paddingSmall
                    }

                    Row {
                        anchors.fill: parent
                        anchors.margins: Theme.paddingSmall
                        spacing: Theme.paddingSmall

                        Image {
                            id: cardImage
                            visible: model && typeof model.card_image === "string" && model.card_image.length > 0
                            width: visible ? Theme.itemSizeMedium : 0
                            height: parent.height
                            source: model && model.card_image ? model.card_image : ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                        }

                        Column {
                            width: parent.width - (cardImage.visible ? Theme.itemSizeMedium + Theme.paddingSmall : 0)
                            anchors.verticalCenter: parent.verticalCenter

                            Label {
                                text: model ? (model.card_title || "") : ""
                                font.pixelSize: Theme.fontSizeTiny
                                font.bold: true
                                color: Theme.highlightColor
                                truncationMode: TruncationMode.Fade
                                width: parent.width
                            }

                            Label {
                                text: model ? (model.card_description || "") : ""
                                font.pixelSize: Theme.fontSizeTiny
                                color: Theme.secondaryColor
                                truncationMode: TruncationMode.Fade
                                maximumLineCount: 2
                                wrapMode: Text.Wrap
                                width: parent.width
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            if (model && model.card_url) {
                                if (appWindow.openLinksInReader) {
                                    pageStack.push(Qt.resolvedUrl("../ReaderPage.qml"), { articleUrl: model.card_url })
                                } else {
                                    Qt.openUrlExternally(model.card_url)
                                }
                            }
                        }
                    }
                }

                // Quote post
                Item {
                    id: quotedPost
                    visible: model && typeof model.quote_uri === "string" && model.quote_uri.length > 0
                    width: parent.width
                    height: visible ? quoteColumn.height + Theme.paddingMedium : 0

                    Rectangle {
                        anchors.fill: parent
                        color: Theme.highlightBackgroundColor
                        opacity: 0.1
                        radius: Theme.paddingSmall
                        border.color: Theme.highlightColor
                        border.width: 1
                    }

                    Column {
                        id: quoteColumn
                        anchors {
                            left: parent.left
                            right: parent.right
                            top: parent.top
                            margins: Theme.paddingSmall
                        }
                        spacing: Theme.paddingSmall

                        Row {
                            spacing: Theme.paddingSmall

                            Image {
                                width: Theme.iconSizeSmall
                                height: width
                                source: model && model.quote_author_avatar ? model.quote_author_avatar : ""
                                asynchronous: true
                            }

                            Label {
                                text: model ? (model.quote_author_display_name || model.quote_author_handle || "") : ""
                                font.pixelSize: Theme.fontSizeTiny
                                font.bold: true
                                color: Theme.highlightColor
                            }

                            Label {
                                text: model ? ("@" + (model.quote_author_handle || "")) : ""
                                font.pixelSize: Theme.fontSizeTiny
                                color: Theme.secondaryColor
                            }
                        }

                        Label {
                            text: model ? (model.quote_text || "") : ""
                            font.pixelSize: Theme.fontSizeTiny
                            color: Theme.primaryColor
                            wrapMode: Text.Wrap
                            width: parent.width
                            maximumLineCount: 3
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            if (model && model.quote_uri) {
                                pageStack.push(Qt.resolvedUrl("../ConversationPage.qml"), {
                                    postUri: model.quote_uri
                                })
                            }
                        }
                    }
                }

            }

            Item { width: Theme.horizontalPageMargin; height: 1 }
        }
    }

    // "X more posts" indicator for collapsed threads
    Item {
        id: collapsedIndicator
        visible: collapsedCount > 0
        width: parent.width
        height: visible ? Theme.itemSizeSmall : 0
        anchors.top: contentColumn.bottom
        anchors.topMargin: Theme.paddingSmall

        Row {
            anchors {
                left: parent.left
                leftMargin: Theme.horizontalPageMargin + Theme.iconSizeMedium + Theme.paddingMedium
                verticalCenter: parent.verticalCenter
            }
            spacing: Theme.paddingSmall

            Rectangle {
                width: Theme.paddingSmall
                height: Theme.iconSizeSmall
                color: Theme.secondaryHighlightColor
                opacity: 0.5
            }

            Label {
                text: qsTr("%n more post(s)", "", collapsedCount)
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.highlightColor
                anchors.verticalCenter: parent.verticalCenter

                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -Theme.paddingMedium
                    onClicked: {
                        // Navigate to full thread view
                        if (model && model.uri) {
                            pageStack.push(Qt.resolvedUrl("../ConversationPage.qml"), {
                                postUri: model.uri
                            })
                        }
                    }
                }
            }
        }
    }

    onClicked: {
        if (model && model.uri) {
            pageStack.push(Qt.resolvedUrl("../ConversationPage.qml"), {
                postUri: model.uri
            })
        }
    }

    onPressAndHold: {
        if (model && model.uri) {
            mnu.open(delegate)
        }
    }

    // Context menu for post actions
    ContextMenu {
        id: mnu

        MenuItem {
            id: mnuLike
            text: localIsLiked ? qsTr("Unlike") : qsTr("Like")
            onClicked: toggleLike()

            Icon {
                id: icLike
                source: localIsLiked ? "image://theme/icon-s-favorite" : "image://theme/icon-s-like"
                color: localIsLiked ? Theme.primaryColor : Theme.highlightColor
                width: Theme.iconSizeSmall
                height: width
                anchors {
                    left: parent.left
                    leftMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
            }

            Label {
                text: localLikeCount
                font.pixelSize: Theme.fontSizeSmall
                color: localIsLiked ? Theme.primaryColor : Theme.highlightColor
                anchors {
                    left: icLike.right
                    leftMargin: Theme.paddingMedium
                    verticalCenter: parent.verticalCenter
                }
            }
        }

        MenuItem {
            id: mnuRepost
            text: localIsReposted ? qsTr("Undo repost") : qsTr("Repost")
            onClicked: toggleRepost()

            Icon {
                id: icRepost
                source: "image://theme/icon-s-retweet"
                color: localIsReposted ? Theme.primaryColor : Theme.highlightColor
                width: Theme.iconSizeSmall
                height: width
                anchors {
                    left: parent.left
                    leftMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
            }

            Label {
                text: localRepostCount
                font.pixelSize: Theme.fontSizeSmall
                color: localIsReposted ? Theme.primaryColor : Theme.highlightColor
                anchors {
                    left: icRepost.right
                    leftMargin: Theme.paddingMedium
                    verticalCenter: parent.verticalCenter
                }
            }
        }

        MenuItem {
            id: mnuReply
            text: qsTr("Reply")
            onClicked: {
                var rootUri = model.reply_root_uri || model.uri
                var rootCid = model.reply_root_cid || model.cid
                pageStack.push(Qt.resolvedUrl("../ComposePage.qml"), {
                    replyTo: {
                        uri: model.uri,
                        cid: model.cid,
                        author: model.author_handle,
                        text: model.text,
                        root_uri: rootUri,
                        root_cid: rootCid
                    }
                })
            }

            Icon {
                id: icReply
                source: "image://theme/icon-s-message"
                color: Theme.highlightColor
                width: Theme.iconSizeSmall
                height: width
                anchors {
                    left: parent.left
                    leftMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
            }

            Label {
                text: model && typeof model.reply_count !== "undefined" ? model.reply_count : 0
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.highlightColor
                anchors {
                    left: icReply.right
                    leftMargin: Theme.paddingMedium
                    verticalCenter: parent.verticalCenter
                }
            }
        }

        MenuItem {
            id: mnuQuote
            text: qsTr("Quote")
            onClicked: {
                pageStack.push(Qt.resolvedUrl("../ComposePage.qml"), {
                    quoteTo: {
                        uri: model.uri,
                        cid: model.cid,
                        author: model.author_handle,
                        author_display_name: model.author_display_name,
                        text: model.text
                    }
                })
            }

            Icon {
                id: icQuote
                source: "image://theme/icon-s-edit"
                color: Theme.highlightColor
                width: Theme.iconSizeSmall
                height: width
                anchors {
                    left: parent.left
                    leftMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
            }
        }

        MenuItem {
            id: mnuDelete
            visible: {
                if (!model) return false
                var account = Logic.getActiveAccount()
                if (!account || !account.did) return false
                return model.author_did === account.did
            }
            text: qsTr("Delete")
            onClicked: {
                remorseDelete.execute(delegate, qsTr("Deleting"), function() {
                    var worker = Qt.createQmlObject('import QtQuick 2.0; WorkerScript { source: "../../lib/Worker.js" }', delegate)
                    worker.sendMessage({
                        action: "deletePost",
                        params: { uri: model.uri },
                        conf: Logic.conf
                    })
                    worker.onMessage = function(msg) {
                        worker.destroy()
                    }
                    // Remove from model if available
                    if (typeof mdl !== "undefined" && typeof index !== "undefined") {
                        mdl.remove(index)
                    }
                })
            }

            Icon {
                id: icDelete
                source: "image://theme/icon-s-clear-opaque-cross"
                color: Theme.highlightColor
                width: Theme.iconSizeSmall
                height: width
                anchors {
                    left: parent.left
                    leftMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
            }
        }
    }

    function formatTime(date) {
        if (!date) return ""
        var now = new Date()
        var d = new Date(date)
        var diff = (now - d) / 1000 // seconds

        if (diff < 60) return qsTr("now")
        if (diff < 3600) return Math.floor(diff / 60) + "m"
        if (diff < 86400) return Math.floor(diff / 3600) + "h"
        if (diff < 604800) return Math.floor(diff / 86400) + "d"

        return Qt.formatDate(d, "MMM d")
    }

    function toggleLike() {
        if (!model || !model.uri || !model.cid) return

        var worker = Qt.createQmlObject('import QtQuick 2.0; WorkerScript { source: "../../lib/Worker.js" }', delegate)

        if (localIsLiked) {
            // Unlike
            worker.sendMessage({
                action: "unlikePost",
                params: {
                    likeUri: localIsLiked,
                    targetUri: model.uri
                },
                conf: Logic.conf
            })
            localIsLiked = ""
            localLikeCount = Math.max(0, localLikeCount - 1)
        } else {
            // Like
            worker.sendMessage({
                action: "likePost",
                params: {
                    uri: model.uri,
                    cid: model.cid
                },
                conf: Logic.conf
            })
            localIsLiked = "pending"
            localLikeCount = localLikeCount + 1
        }

        worker.onMessage = function(msg) {
            if (msg.success && msg.uri) {
                localIsLiked = msg.uri
            }
            worker.destroy()
        }
    }

    function toggleRepost() {
        if (!model || !model.uri || !model.cid) return

        var worker = Qt.createQmlObject('import QtQuick 2.0; WorkerScript { source: "../../lib/Worker.js" }', delegate)

        if (localIsReposted) {
            // Unrepost
            worker.sendMessage({
                action: "unrepost",
                params: {
                    repostUri: localIsReposted,
                    targetUri: model.uri
                },
                conf: Logic.conf
            })
            localIsReposted = ""
            localRepostCount = Math.max(0, localRepostCount - 1)
        } else {
            // Repost
            worker.sendMessage({
                action: "repost",
                params: {
                    uri: model.uri,
                    cid: model.cid
                },
                conf: Logic.conf
            })
            localIsReposted = "pending"
            localRepostCount = localRepostCount + 1
        }

        worker.onMessage = function(msg) {
            if (msg.success && msg.uri) {
                localIsReposted = msg.uri
            }
            worker.destroy()
        }
    }
}
