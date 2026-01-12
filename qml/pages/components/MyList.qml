import QtQuick 2.2
import Sailfish.Silica 1.0
import "../../lib/API.js" as Logic
import "."

SilicaListView {
    id: myList

    clip: true

    property bool debug: false
    property string type
    property string title
    property string description
    property ListModel mdl: ListModel {}
    property variant params: ({})
    property bool autoLoadMore: true
    property bool loadStarted: false
    property int scrollOffset
    property bool notifier: false
    property bool reachedEnd: false
    property bool hasLoadedOnce: false
    property bool isCurrentTab: false
    property string cursor: ""

    model: mdl

    signal notify(string what, int num)
    signal openDrawer(bool setDrawer)
    signal send(string notice)

    onIsCurrentTabChanged: {
        if (isCurrentTab && !hasLoadedOnce) {
            if (debug) console.log("Lazy loading: " + title)
            loadData("prepend")
            hasLoadedOnce = true
        }
    }

    header: PageHeader {
        title: myList.title
        description: myList.description
    }

    BusyLabel {
        id: myListBusyLabel
        running: model.count === 0 && timeoutTimer.running
        anchors {
            horizontalCenter: parent.horizontalCenter
            verticalCenter: parent.verticalCenter
        }

        Timer {
            id: timeoutTimer
            interval: 5000
            running: true
        }
    }

    ViewPlaceholder {
        id: loadStatusPlaceholder
        enabled: model.count === 0 && !myListBusyLabel.running
        text: hasLoadedOnce ? qsTr("Nothing found") : qsTr("Loading...")
    }

    PullDownMenu {
        MenuItem {
            text: qsTr("Settings")
            onClicked: {
                pageStack.push(Qt.resolvedUrl("../SettingsPage.qml"))
            }
        }
        MenuItem {
            text: qsTr("My Profile")
            onClicked: {
                var account = Logic.getActiveAccount()
                if (account && account.did) {
                    pageStack.push(Qt.resolvedUrl("../ProfilePage.qml"), {
                        actor: account.did
                    })
                }
            }
        }
        MenuItem {
            text: qsTr("New Post")
            onClicked: {
                pageStack.push(Qt.resolvedUrl("../ComposePage.qml"))
            }
        }
        MenuItem {
            text: qsTr("Reload")
            onClicked: {
                loadData("prepend")
            }
        }
    }

    delegate: Loader {
        id: delegateLoader
        width: parent.width
        sourceComponent: notifier ? notificationDelegate : postDelegate

        // Pass model data to loaded component
        property var itemModel: model
    }

    Component {
        id: postDelegate
        VisualContainer {
            // Access model through parent Loader
            property var model: parent.itemModel
        }
    }

    Component {
        id: notificationDelegate
        NotificationItem {
            // Access model through parent Loader
            property var model: parent.itemModel
        }
    }

    add: Transition {
        NumberAnimation { property: "opacity"; from: 0; to: 1.0; duration: 400 }
    }

    remove: Transition {
        NumberAnimation { property: "opacity"; from: 1.0; to: 0; duration: 400 }
    }

    onCountChanged: {
        if (debug) console.log("count changed on: " + title)
        if (count === 0) {
            loadData("prepend")
            timeoutTimer.start()
        }
    }

    footer: Item {
        visible: autoLoadMore
        width: parent.width
        height: Theme.itemSizeLarge

        BusyIndicator {
            running: loadStarted
            visible: myListBusyLabel.running ? false : true
            size: BusyIndicatorSize.Small
            anchors {
                verticalCenter: parent.verticalCenter
                horizontalCenter: parent.horizontalCenter
            }
        }
    }

    onContentYChanged: {
        if (Math.abs(contentY - scrollOffset) > Theme.itemSizeMedium) {
            openDrawer(contentY - scrollOffset > 0 ? false : true)
            scrollOffset = contentY
        }
        if (footerItem && contentY + height > footerItem.y && !loadStarted && autoLoadMore && !reachedEnd && cursor) {
            loadStarted = true
            console.log("Loading more: " + title + " (append)")
            loadData("append")
        }
    }

    VerticalScrollDecorator {}

    WorkerScript {
        id: worker
        source: "../../lib/Worker.js"

        onMessage: {
            if (messageObject.error) {
                if (debug) console.log("Error: " + JSON.stringify(messageObject.error))
                loadStarted = false
                return
            }

            if (debug) console.log(JSON.stringify(messageObject))

            if (messageObject.success) {
                loadStarted = false

                // Update cursor for pagination
                if (messageObject.cursor) {
                    cursor = messageObject.cursor
                } else if (messageObject.mode === "append") {
                    // No cursor returned = end of timeline
                    reachedEnd = true
                }

                // Reset reachedEnd on successful prepend
                if (messageObject.mode === "prepend" && messageObject.itemsCount > 0) {
                    reachedEnd = false
                }

                // Fire notifications
                if (notifier && messageObject.mode === "prepend") {
                    // TODO: Implement notification firing
                }
            }
        }
    }

    Timer {
        triggeredOnStart: false
        interval: {
            if (title === "Home") return 5 * 60 * 1000
            if (title === "Notifications") return 3 * 60 * 1000
            return 10 * 60 * 1000
        }
        running: isCurrentTab || notifier
        repeat: true
        onTriggered: {
            if (debug) console.log(title + ' timer triggered')
            if (!loadStarted) loadData("prepend")
        }
    }

    function loadData(mode) {
        if (debug) console.log('loadData called: ' + mode + " in " + title)

        var p = {}

        // Copy params
        for (var key in params) {
            p[key] = params[key]
        }

        // Add cursor for pagination
        if (mode === "append" && cursor) {
            p.cursor = cursor
        }

        // Collect current IDs for deduplication
        var ids = []
        for (var i = 0; i < model.count; i++) {
            ids.push(model.get(i).id)
        }
        if (ids.length > 0) {
            p.ids = ids
        }

        var msg = {
            action: type,
            params: p,
            model: model,
            mode: mode,
            conf: Logic.conf
        }

        if (type !== "") {
            worker.sendMessage(msg)
        }
    }
}
