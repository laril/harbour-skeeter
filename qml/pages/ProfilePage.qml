import QtQuick 2.0
import Sailfish.Silica 1.0
import "../lib/API.js" as Logic
import "./components/"

Page {
    id: profilePage

    property bool debug: false
    property string actor: ""  // DID or handle
    property var profile: null
    property bool isLoading: true

    allowedOrientations: Orientation.All

    ListModel {
        id: postsModel
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: contentColumn.height

        PullDownMenu {
            MenuItem {
                text: qsTr("Refresh")
                onClicked: loadProfile()
            }
            MenuItem {
                text: qsTr("Open in Browser")
                onClicked: {
                    var handle = profile ? profile.handle : actor
                    Qt.openUrlExternally("https://bsky.app/profile/" + handle)
                }
            }
            MenuItem {
                visible: profile && profile.did !== Logic.conf.accounts[Logic.conf.activeAccount].did
                text: profile && profile.is_muted ? qsTr("Unmute") : qsTr("Mute")
                enabled: !muteBusy
                onClicked: {
                    if (profile.is_muted) {
                        unmuteUser()
                    } else {
                        muteUser()
                    }
                }
            }
            MenuItem {
                visible: profile && profile.did !== Logic.conf.accounts[Logic.conf.activeAccount].did
                text: profile && profile.blocking_uri ? qsTr("Unblock") : qsTr("Block")
                enabled: !blockBusy
                onClicked: {
                    if (profile.blocking_uri) {
                        unblockUser()
                    } else {
                        blockUser()
                    }
                }
            }
        }

        Column {
            id: contentColumn
            width: parent.width

            // Banner image
            Item {
                width: parent.width
                height: Theme.itemSizeExtraLarge * 2

                Image {
                    id: bannerImage
                    anchors.fill: parent
                    source: profile && profile.banner ? profile.banner : ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true

                    Rectangle {
                        anchors.fill: parent
                        color: Theme.highlightDimmerColor
                        visible: bannerImage.status !== Image.Ready
                    }
                }

                // Gradient overlay for text readability
                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "transparent" }
                        GradientStop { position: 1.0; color: Theme.highlightDimmerColor }
                    }
                }
            }

            // Profile info section
            Item {
                width: parent.width
                height: profileInfoColumn.height + Theme.paddingLarge * 2

                Column {
                    id: profileInfoColumn
                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                        topMargin: -Theme.itemSizeLarge / 2
                        leftMargin: Theme.horizontalPageMargin
                        rightMargin: Theme.horizontalPageMargin
                    }
                    spacing: Theme.paddingMedium

                    // Avatar
                    Image {
                        id: avatarImage
                        width: Theme.itemSizeLarge
                        height: width
                        source: profile && profile.avatar ? profile.avatar : ""
                        asynchronous: true
                        smooth: true

                        Rectangle {
                            anchors.fill: parent
                            color: Theme.highlightDimmerColor
                            visible: avatarImage.status !== Image.Ready
                            radius: width / 2

                            Icon {
                                anchors.centerIn: parent
                                source: "image://theme/icon-m-contact"
                            }
                        }

                        layer.enabled: true
                        layer.effect: ShaderEffect {
                            property variant source: avatarImage
                        }
                    }

                    // Display name
                    Label {
                        text: profile ? profile.display_name : ""
                        font.pixelSize: Theme.fontSizeLarge
                        font.bold: true
                        color: Theme.highlightColor
                        width: parent.width
                        truncationMode: TruncationMode.Fade
                    }

                    // Handle
                    Label {
                        text: profile ? ("@" + profile.handle) : ("@" + actor)
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.secondaryColor
                        width: parent.width
                        truncationMode: TruncationMode.Fade
                    }

                    // Bio/Description
                    Label {
                        visible: profile && profile.description && profile.description.length > 0
                        text: profile ? profile.description : ""
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.primaryColor
                        wrapMode: Text.Wrap
                        width: parent.width
                    }

                    // Stats row
                    Row {
                        width: parent.width
                        spacing: Theme.paddingLarge

                        Column {
                            Label {
                                text: profile ? profile.posts_count.toString() : "0"
                                font.pixelSize: Theme.fontSizeMedium
                                font.bold: true
                                color: Theme.highlightColor
                            }
                            Label {
                                text: qsTr("Posts")
                                font.pixelSize: Theme.fontSizeTiny
                                color: Theme.secondaryColor
                            }
                        }

                        Column {
                            Label {
                                text: profile ? profile.following_count.toString() : "0"
                                font.pixelSize: Theme.fontSizeMedium
                                font.bold: true
                                color: Theme.highlightColor
                            }
                            Label {
                                text: qsTr("Following")
                                font.pixelSize: Theme.fontSizeTiny
                                color: Theme.secondaryColor
                            }
                        }

                        Column {
                            Label {
                                text: profile ? profile.followers_count.toString() : "0"
                                font.pixelSize: Theme.fontSizeMedium
                                font.bold: true
                                color: Theme.highlightColor
                            }
                            Label {
                                text: qsTr("Followers")
                                font.pixelSize: Theme.fontSizeTiny
                                color: Theme.secondaryColor
                            }
                        }
                    }

                    // Follow status and button row
                    Row {
                        spacing: Theme.paddingMedium

                        // Follow/Unfollow button (not shown on own profile)
                        Button {
                            id: followButton
                            visible: profile && profile.did !== Logic.conf.accounts[Logic.conf.activeAccount].did
                            text: profile && profile.is_following ? qsTr("Unfollow") : qsTr("Follow")
                            preferredWidth: Theme.buttonWidthSmall
                            enabled: !followBusy

                            onClicked: {
                                if (profile.is_following) {
                                    unfollowUser()
                                } else {
                                    followUser()
                                }
                            }

                            BusyIndicator {
                                anchors.centerIn: parent
                                size: BusyIndicatorSize.Small
                                running: followBusy
                            }
                        }

                        // "Follows you" badge
                        Label {
                            visible: profile && profile.is_followed_by
                            text: qsTr("Follows you")
                            font.pixelSize: Theme.fontSizeTiny
                            color: Theme.highlightColor
                            anchors.verticalCenter: parent.verticalCenter

                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: -Theme.paddingSmall
                                color: Theme.highlightBackgroundColor
                                opacity: 0.2
                                radius: Theme.paddingSmall
                                z: -1
                            }
                        }
                    }
                }
            }

            // Section header for posts
            SectionHeader {
                text: qsTr("Posts")
            }

            // Posts list
            Repeater {
                model: postsModel

                delegate: VisualContainer {
                    width: profilePage.width
                }
            }

            // Load more indicator
            Item {
                width: parent.width
                height: Theme.itemSizeLarge
                visible: postsModel.count > 0

                BusyIndicator {
                    anchors.centerIn: parent
                    running: isLoadingMore
                    size: BusyIndicatorSize.Small
                }
            }
        }

        VerticalScrollDecorator {}
    }

    property bool isLoadingMore: false
    property string postsCursor: ""
    property bool followBusy: false
    property bool muteBusy: false
    property bool blockBusy: false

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

            if (messageObject.action === "getProfile") {
                isLoading = false
                if (messageObject.success && messageObject.profile) {
                    profile = messageObject.profile
                    // Load posts after profile loads
                    loadPosts()
                }
            } else if (messageObject.action === "getAuthorFeed") {
                isLoadingMore = false
                if (messageObject.success) {
                    postsCursor = messageObject.cursor || ""
                }
            } else if (messageObject.action === "follow") {
                followBusy = false
                if (messageObject.success && messageObject.uri) {
                    // Update profile with new follow URI
                    profile.is_following = messageObject.uri
                    profile = profile // Trigger binding update
                }
            } else if (messageObject.action === "unfollow") {
                followBusy = false
                if (messageObject.success) {
                    profile.is_following = ""
                    profile = profile // Trigger binding update
                }
            } else if (messageObject.action === "muteActor") {
                muteBusy = false
                if (messageObject.success) {
                    profile.is_muted = true
                    profile = profile
                }
            } else if (messageObject.action === "unmuteActor") {
                muteBusy = false
                if (messageObject.success) {
                    profile.is_muted = false
                    profile = profile
                }
            } else if (messageObject.action === "blockActor") {
                blockBusy = false
                if (messageObject.success && messageObject.uri) {
                    profile.blocking_uri = messageObject.uri
                    profile = profile
                }
            } else if (messageObject.action === "unblockActor") {
                blockBusy = false
                if (messageObject.success) {
                    profile.blocking_uri = ""
                    profile = profile
                }
            }
        }
    }

    Component.onCompleted: {
        if (actor) {
            loadProfile()
        }
    }

    function loadProfile() {
        isLoading = true
        postsModel.clear()

        worker.sendMessage({
            action: "getProfile",
            params: {
                actor: actor
            },
            conf: Logic.conf
        })
    }

    function loadPosts() {
        isLoadingMore = true

        worker.sendMessage({
            action: "getAuthorFeed",
            params: {
                actor: actor,
                cursor: postsCursor,
                limit: 30
            },
            model: postsModel,
            mode: "append",
            conf: Logic.conf
        })
    }

    function followUser() {
        if (!profile || !profile.did) return
        followBusy = true

        worker.sendMessage({
            action: "follow",
            params: {
                did: profile.did
            },
            conf: Logic.conf
        })
    }

    function unfollowUser() {
        if (!profile || !profile.is_following) return
        followBusy = true

        worker.sendMessage({
            action: "unfollow",
            params: {
                followUri: profile.is_following
            },
            conf: Logic.conf
        })
    }

    function muteUser() {
        if (!profile || !profile.did) return
        muteBusy = true

        worker.sendMessage({
            action: "muteActor",
            params: {
                did: profile.did
            },
            conf: Logic.conf
        })
    }

    function unmuteUser() {
        if (!profile || !profile.did) return
        muteBusy = true

        worker.sendMessage({
            action: "unmuteActor",
            params: {
                did: profile.did
            },
            conf: Logic.conf
        })
    }

    function blockUser() {
        if (!profile || !profile.did) return
        blockBusy = true

        worker.sendMessage({
            action: "blockActor",
            params: {
                did: profile.did
            },
            conf: Logic.conf
        })
    }

    function unblockUser() {
        if (!profile || !profile.blocking_uri) return
        blockBusy = true

        worker.sendMessage({
            action: "unblockActor",
            params: {
                blockUri: profile.blocking_uri,
                did: profile.did
            },
            conf: Logic.conf
        })
    }
}
