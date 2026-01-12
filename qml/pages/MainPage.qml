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
                var lists = [tlHome, tlDiscover, tlNotifications]
                if (lists[vIndex]) {
                    lists[vIndex].positionViewAtBeginning()
                }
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

        MyList {
            id: tlDiscover
            title: qsTr("Discover")
            type: "getPopularFeed"
            mdl: Logic.modelTLdiscover
            width: isPortrait ? slideshow.itemWidth : slideshow.itemWidth - Theme.itemSizeLarge
            height: slideshow.itemHeight
            onOpenDrawer: isPortrait ? infoPanel.open = setDrawer : infoPanel.open = true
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
            // Load notifications at startup for badge count
            tlNotifications.loadData("prepend")
            tlNotifications.hasLoadedOnce = true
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
