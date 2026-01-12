import QtQuick 2.0
import Sailfish.Silica 1.0
import "../lib/API.js" as Logic

Page {
    id: composePage

    property bool debug: false
    property var replyTo: null  // { uri, cid, author, text, root_uri, root_cid }
    property var quoteTo: null  // { uri, cid, author, author_display_name, text }
    property int maxChars: 300
    property bool isPosting: false
    property int graphemeCount: countGraphemes(toot.text)

    // Count graphemes (user-perceived characters) instead of UTF-16 code units
    // Bluesky uses graphemes for the 300 character limit
    function countGraphemes(str) {
        if (!str || str.length === 0) return 0

        // Regex to match grapheme clusters:
        // - Emoji sequences with ZWJ (Zero Width Joiner)
        // - Regional indicator pairs (flags)
        // - Emoji with skin tone modifiers
        // - Combining character sequences
        // - Surrogate pairs
        // - Regular characters
        var graphemeRegex = /(?:\uD83D[\uDC00-\uDFFF]|\uD83C[\uDC00-\uDFFF]|\uD83E[\uDD00-\uDFFF])(?:\uD83C[\uDFFB-\uDFFF])?(?:\u200D(?:\uD83D[\uDC00-\uDFFF]|\uD83C[\uDC00-\uDFFF]|\uD83E[\uDD00-\uDFFF])(?:\uD83C[\uDFFB-\uDFFF])?)*|\uD83C[\uDDE6-\uDDFF]\uD83C[\uDDE6-\uDDFF]|[\uD800-\uDBFF][\uDC00-\uDFFF]|[\s\S][\u0300-\u036F\u0483-\u0489\u0591-\u05BD\u05BF\u05C1\u05C2\u05C4\u05C5\u05C7\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06DC\u06DF-\u06E4\u06E7\u06E8\u06EA-\u06ED\u0711\u0730-\u074A\u07A6-\u07B0\u07EB-\u07F3\u0816-\u0819\u081B-\u0823\u0825-\u0827\u0829-\u082D\u0859-\u085B\u08E3-\u0903\u093A-\u093C\u093E-\u094F\u0951-\u0957\u0962\u0963\u0981-\u0983\u09BC\u09BE-\u09C4\u09C7\u09C8\u09CB-\u09CD\u09D7\u09E2\u09E3\uFE20-\uFE2F]*|[\s\S]/g

        var matches = str.match(graphemeRegex)
        return matches ? matches.length : 0
    }

    allowedOrientations: Orientation.All

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        PullDownMenu {
            MenuItem {
                text: qsTr("Post")
                enabled: graphemeCount > 0 && graphemeCount <= maxChars && !isPosting
                onClicked: submitPost()
            }
        }

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingSmall

            PageHeader {
                title: replyTo ? qsTr("Reply") : (quoteTo ? qsTr("Quote") : qsTr("New Post"))
            }

            // Reply context
            Item {
                visible: replyTo !== null
                width: parent.width - Theme.horizontalPageMargin * 2
                height: visible ? replyContextColumn.height + Theme.paddingMedium * 2 : 0
                anchors.horizontalCenter: parent.horizontalCenter

                Rectangle {
                    anchors.fill: parent
                    color: Theme.highlightBackgroundColor
                    opacity: 0.1
                    radius: Theme.paddingSmall
                    border.color: Theme.highlightColor
                    border.width: 1
                }

                Column {
                    id: replyContextColumn
                    width: parent.width - Theme.paddingMedium * 2
                    anchors.centerIn: parent
                    spacing: Theme.paddingSmall

                    Row {
                        spacing: Theme.paddingSmall

                        Icon {
                            source: "image://theme/icon-s-repost"
                            width: Theme.iconSizeExtraSmall
                            height: width
                            color: Theme.highlightColor
                        }

                        Label {
                            text: qsTr("Replying to @%1").arg(replyTo ? replyTo.author : "")
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.highlightColor
                        }
                    }

                    Label {
                        text: replyTo ? replyTo.text : ""
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.secondaryColor
                        wrapMode: Text.Wrap
                        width: parent.width
                        maximumLineCount: 4
                        elide: Text.ElideRight
                    }
                }
            }

            // Quote context
            Item {
                visible: quoteTo !== null
                width: parent.width - Theme.horizontalPageMargin * 2
                height: visible ? quoteContextColumn.height + Theme.paddingMedium * 2 : 0
                anchors.horizontalCenter: parent.horizontalCenter

                Rectangle {
                    anchors.fill: parent
                    color: Theme.highlightBackgroundColor
                    opacity: 0.1
                    radius: Theme.paddingSmall
                    border.color: Theme.highlightColor
                    border.width: 1
                }

                Column {
                    id: quoteContextColumn
                    width: parent.width - Theme.paddingMedium * 2
                    anchors.centerIn: parent
                    spacing: Theme.paddingSmall

                    Row {
                        spacing: Theme.paddingSmall

                        Icon {
                            source: "image://theme/icon-s-edit"
                            width: Theme.iconSizeExtraSmall
                            height: width
                            color: Theme.highlightColor
                        }

                        Label {
                            text: qsTr("Quoting @%1").arg(quoteTo ? quoteTo.author : "")
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.highlightColor
                        }
                    }

                    Label {
                        text: quoteTo ? quoteTo.text : ""
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.secondaryColor
                        wrapMode: Text.Wrap
                        width: parent.width
                        maximumLineCount: 4
                        elide: Text.ElideRight
                    }
                }
            }

            // Progress bar
            Rectangle {
                width: parent.width
                height: 3
                color: Theme.highlightBackgroundColor
                opacity: 0.3

                Rectangle {
                    width: graphemeCount ? parent.width * Math.min(graphemeCount / maxChars, 1) : 0
                    height: parent.height
                    color: {
                        var remaining = maxChars - graphemeCount
                        if (remaining < 0) return Theme.errorColor
                        if (remaining < 20) return Theme.highlightColor
                        return Theme.highlightBackgroundColor
                    }
                }
            }

            // Text input area
            TextArea {
                id: toot
                width: parent.width
                height: Math.max(
                    composePage.isPortrait ? composePage.height * 0.4 : composePage.height * 0.5,
                    implicitHeight
                )
                placeholderText: replyTo ? qsTr("Write your reply...") : (quoteTo ? qsTr("Add your comment...") : qsTr("What's on your mind?"))
                font.pixelSize: Theme.fontSizeSmall
                color: graphemeCount > maxChars ? Theme.errorColor : Theme.primaryColor
                focus: true
                autoScrollEnabled: true
                labelVisible: false
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignLeft
            }

            // Bottom toolbar
            Item {
                width: parent.width
                height: Theme.itemSizeMedium

                // Character counter
                Label {
                    id: charCounter
                    anchors {
                        left: parent.left
                        leftMargin: Theme.horizontalPageMargin
                        verticalCenter: parent.verticalCenter
                    }
                    text: (maxChars - graphemeCount).toString()
                    font.pixelSize: Theme.fontSizeMedium
                    font.bold: true
                    color: {
                        var remaining = maxChars - graphemeCount
                        if (remaining < 0) return Theme.errorColor
                        if (remaining < 20) return Theme.highlightColor
                        return Theme.secondaryColor
                    }
                }

                // Send button
                IconButton {
                    id: btnSend
                    anchors {
                        right: parent.right
                        rightMargin: Theme.horizontalPageMargin
                        verticalCenter: parent.verticalCenter
                    }
                    icon.source: "image://theme/icon-m-send"
                    icon.color: pressed ? Theme.highlightColor : Theme.primaryColor
                    enabled: graphemeCount > 0 && graphemeCount <= maxChars && !isPosting
                    onClicked: submitPost()
                }
            }

            // Error message
            Label {
                id: errorLabel
                width: parent.width - Theme.horizontalPageMargin * 2
                anchors.horizontalCenter: parent.horizontalCenter
                color: Theme.errorColor
                wrapMode: Text.Wrap
                visible: text.length > 0
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: Theme.fontSizeSmall
            }
        }

        VerticalScrollDecorator {}
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: isPosting
    }

    WorkerScript {
        id: worker
        source: "../lib/Worker.js"

        onMessage: {
            if (debug) console.log(JSON.stringify(messageObject))

            isPosting = false

            if (messageObject.success) {
                // Post successful - go back
                pageStack.pop()
            } else {
                // Show error
                if (messageObject.error) {
                    errorLabel.text = messageObject.error.message || qsTr("Failed to post. Please try again.")
                } else {
                    errorLabel.text = qsTr("Failed to post. Please try again.")
                }
            }
        }
    }

    function submitPost() {
        if (graphemeCount === 0 || graphemeCount > maxChars || isPosting) {
            return
        }

        isPosting = true
        errorLabel.text = ""

        var params = {
            text: toot.text
        }

        // Add reply reference if replying
        // Bluesky requires both root (original post in thread) and parent (post being replied to)
        if (replyTo && replyTo.uri && replyTo.cid) {
            var rootUri = replyTo.root_uri || replyTo.uri
            var rootCid = replyTo.root_cid || replyTo.cid

            params.reply = {
                root: {
                    uri: rootUri,
                    cid: rootCid
                },
                parent: {
                    uri: replyTo.uri,
                    cid: replyTo.cid
                }
            }
        }

        // Add quote embed if quoting
        if (quoteTo && quoteTo.uri && quoteTo.cid) {
            params.quote = {
                uri: quoteTo.uri,
                cid: quoteTo.cid
            }
        }

        worker.sendMessage({
            action: "createPost",
            params: params,
            conf: Logic.conf
        })
    }
}
