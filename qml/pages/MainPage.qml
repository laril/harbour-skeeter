import QtQuick 2.0
import Sailfish.Silica 1.0
import "../lib/API.js" as Logic
import "./components/"

Page {
    id: mainPage

    property bool debug: false
    property bool isFirstPage: true

    allowedOrientations: Orientation.All

    DockedPanel {
        id: infoPanel
        open: true
        width: isPortrait ? parent.width : Theme.itemSizeLarge
        height: isPortrait ? Theme.itemSizeLarge : parent.height
        dock: isPortrait ? Dock.Bottom : Dock.Right

        NavigationPanel {
            id: navigation
            isPortrait: mainPage.isPortrait
            onSlideshowShow: {
                if (debug) console.log("Navigate to: " + vIndex)
                slideshow.positionViewAtIndex(vIndex, ListView.SnapToItem)
            }
            onScrollToTop: {
                if (vIndex === 0) tlHome.positionViewAtBeginning()
                else if (vIndex === 1) tlDiscover.positionViewAtBeginning()
                else if (vIndex === 2) tlNotifications.positionViewAtBeginning()
            }
        }
    }

    VisualItemModel {
        id: visualModel

        MyList {
            id: tlHome
            title: qsTr("Home")
            type: "getTimeline"
            mdl: Logic.modelTLhome
            width: isPortrait ? slideshow.itemWidth : slideshow.itemWidth - Theme.itemSizeLarge
            height: slideshow.itemHeight
            onOpenDrawer: isPortrait ? infoPanel.open = setDrawer : infoPanel.open = true
        }

        Item {
            id: discoverContainer
            width: isPortrait ? slideshow.itemWidth : slideshow.itemWidth - Theme.itemSizeLarge
            height: slideshow.itemHeight

            property var savedFeeds: []
            property int currentFeedIndex: -1  // -1 = What's Hot (default)

            // Feed selector row
            Item {
                id: feedSelectorContainer
                width: parent.width
                height: discoverContainer.savedFeeds.length > 0 ? Theme.itemSizeSmall : 0
                visible: discoverContainer.savedFeeds.length > 0
                z: 1

                // Background
                Rectangle {
                    anchors.fill: parent
                    color: Theme.highlightDimmerColor
                    opacity: 0.5
                }

                // Horizontal scrollable feed buttons
                SilicaFlickable {
                    anchors.fill: parent
                    contentWidth: feedRow.x + feedRow.childrenRect.width + Theme.horizontalPageMargin
                    clip: true

                    Row {
                        id: feedRow
                        height: parent.height
                        spacing: Theme.paddingSmall
                        x: Theme.horizontalPageMargin

                        // Default "What's Hot" button
                        BackgroundItem {
                            width: whatsHotLabel.width + Theme.paddingLarge * 2
                            height: parent.height

                            Rectangle {
                                anchors.fill: parent
                                color: discoverContainer.currentFeedIndex === -1 ? Theme.highlightBackgroundColor : "transparent"
                                opacity: 0.3
                                radius: Theme.paddingSmall
                            }

                            Label {
                                id: whatsHotLabel
                                anchors.centerIn: parent
                                text: qsTr("What's Hot")
                                font.pixelSize: Theme.fontSizeSmall
                                color: discoverContainer.currentFeedIndex === -1 ? Theme.highlightColor : Theme.primaryColor
                            }

                            onClicked: {
                                if (discoverContainer.currentFeedIndex !== -1) {
                                    discoverContainer.currentFeedIndex = -1
                                    discoverContainer.switchToFeed(-1)
                                }
                            }
                        }

                        // Saved feeds buttons
                        Repeater {
                            model: discoverContainer.savedFeeds

                            BackgroundItem {
                                width: feedLabel.width + Theme.paddingLarge * 2
                                height: feedRow.height

                                Rectangle {
                                    anchors.fill: parent
                                    color: discoverContainer.currentFeedIndex === index ? Theme.highlightBackgroundColor : "transparent"
                                    opacity: 0.3
                                    radius: Theme.paddingSmall
                                }

                                Label {
                                    id: feedLabel
                                    anchors.centerIn: parent
                                    text: modelData.displayName || qsTr("Feed")
                                    font.pixelSize: Theme.fontSizeSmall
                                    color: discoverContainer.currentFeedIndex === index ? Theme.highlightColor : Theme.primaryColor
                                }

                                onClicked: {
                                    if (discoverContainer.currentFeedIndex !== index) {
                                        discoverContainer.currentFeedIndex = index
                                        discoverContainer.switchToFeed(index)
                                    }
                                }
                            }
                        }
                    }

                    HorizontalScrollDecorator {}
                }
            }

            MyList {
                id: tlDiscover
                title: qsTr("Feeds")
                type: "getPopularFeed"
                mdl: Logic.modelTLdiscover
                width: parent.width
                height: parent.height - feedSelectorContainer.height
                anchors.top: feedSelectorContainer.bottom
                onOpenDrawer: isPortrait ? infoPanel.open = setDrawer : infoPanel.open = true

                property string feedUri: ""
            }

            function switchToFeed(index) {
                console.log("switchToFeed called with index: " + index)

                // Reset state (don't clear model here - let worker do it to avoid sync issues)
                tlDiscover.cursor = ""
                tlDiscover.reachedEnd = false
                tlDiscover.hasLoadedOnce = false

                if (index === -1) {
                    // What's Hot
                    console.log("Switching to What's Hot feed")
                    tlDiscover.type = "getPopularFeed"
                    tlDiscover.feedUri = ""
                    tlDiscover.params = {}
                } else {
                    // Custom feed
                    var feed = discoverContainer.savedFeeds[index]
                    console.log("Switching to feed: " + (feed ? feed.displayName : "unknown") + " uri: " + (feed ? feed.uri : "none"))
                    tlDiscover.type = "getFeed"
                    tlDiscover.feedUri = feed.uri
                    tlDiscover.params = { feedUri: feed.uri }
                }

                // Reload with clearFirst flag to have worker clear model
                tlDiscover.loadData("prepend", true)
            }

            // Keep subscription object alive as a property
            property var feedSubscriber: null

            // Timer to check for feeds if subscription misses the event
            Timer {
                id: feedCheckTimer
                interval: 500
                repeat: true
                running: discoverContainer.savedFeeds.length === 0
                onTriggered: {
                    if (Logic.conf['savedFeeds'] && Logic.conf['savedFeeds'].length > 0) {
                        console.log("Discover: found feeds via timer: " + Logic.conf['savedFeeds'].length)
                        discoverContainer.savedFeeds = Logic.conf['savedFeeds']
                        running = false
                    }
                }
            }

            Component.onCompleted: {
                console.log("Discover container onCompleted")

                // Subscribe to saved feeds loaded event
                discoverContainer.feedSubscriber = {}
                Logic.mediator.installTo(discoverContainer.feedSubscriber)
                discoverContainer.feedSubscriber.subscribe('savedFeedsLoaded', function(feeds) {
                    console.log("Discover: received savedFeedsLoaded with " + feeds.length + " feeds")
                    discoverContainer.savedFeeds = feeds
                })

                // Check if feeds already loaded
                if (Logic.conf['savedFeeds'] && Logic.conf['savedFeeds'].length > 0) {
                    console.log("Discover: feeds already available: " + Logic.conf['savedFeeds'].length)
                    discoverContainer.savedFeeds = Logic.conf['savedFeeds']
                }
            }
        }

        MyList {
            id: tlNotifications
            title: qsTr("Notifications")
            type: "getNotifications"
            notifier: true
            mdl: Logic.modelTLnotifications
            width: isPortrait ? slideshow.itemWidth : slideshow.itemWidth - Theme.itemSizeLarge
            height: slideshow.itemHeight
            onOpenDrawer: isPortrait ? infoPanel.open = setDrawer : infoPanel.open = true
        }
    }

    function updateCurrentTab(index) {
        tlHome.isCurrentTab = (index === 0)
        tlDiscover.isCurrentTab = (index === 1)
        tlNotifications.isCurrentTab = (index === 2)
    }

    SlideshowView {
        id: slideshow
        width: parent.width
        height: parent.height
        itemWidth: parent.width
        itemHeight: height
        clip: true
        model: visualModel

        onCurrentIndexChanged: {
            navigation.slideshowIndexChanged(currentIndex)
            updateCurrentTab(currentIndex)
        }

        anchors {
            fill: parent
            top: parent.top
            rightMargin: isPortrait ? 0 : infoPanel.visibleSize
            bottomMargin: isPortrait ? infoPanel.visibleSize : 0
        }

        Component.onCompleted: {
            updateCurrentTab(0)
            // MyList components now self-initialize via onWorkerReadyChanged
        }
    }

    IconButton {
        id: newPost
        width: Theme.iconSizeLarge
        height: width
        visible: !isPortrait ? true : !infoPanel.open
        icon.source: "image://theme/icon-l-add"
        anchors {
            right: (mainPage.isPortrait ? parent.right : infoPanel.left)
            rightMargin: isPortrait ? Theme.paddingLarge : Theme.paddingLarge * 0.8
            bottom: (mainPage.isPortrait ? infoPanel.top : parent.bottom)
            bottomMargin: Theme.paddingLarge
        }
        onClicked: {
            pageStack.push(Qt.resolvedUrl("ComposePage.qml"))
        }
    }

    function onLinkActivated(href) {
        if (debug) console.log("onLinkActivated: " + href)

        // Handle mention links
        if (href.indexOf("mention://") === 0) {
            var did = href.substring(10)
            pageStack.push(Qt.resolvedUrl("ProfilePage.qml"), { actor: did })
            return
        }

        // Handle tag links
        if (href.indexOf("tag://") === 0) {
            var tag = href.substring(6)
            // TODO: Implement tag search
            console.log("Tag search not yet implemented: " + tag)
            return
        }

        // Handle AT URIs
        if (href.indexOf("at://") === 0) {
            var parsed = Logic.parseAtUri(href)
            if (parsed.type === "post") {
                pageStack.push(Qt.resolvedUrl("ConversationPage.qml"), {
                    postUri: parsed.uri
                })
            } else if (parsed.type === "profile") {
                pageStack.push(Qt.resolvedUrl("ProfilePage.qml"), { actor: parsed.actor })
            }
            return
        }

        // External link
        Qt.openUrlExternally(href)
    }
}
