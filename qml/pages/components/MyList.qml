import QtQuick 2.2
import Sailfish.Silica 1.0
import "../../lib/API.js" as Logic
import "."

SilicaListView {
    id: myList

    clip: true

    property bool debug: true
    property string type
    property string title
    property string description
    property ListModel mdl: ListModel {}
    property variant params: ({})
    property bool autoLoadMore: true
    property bool loadStarted: false
    property bool refreshInProgress: false
    property int scrollOffset
    property bool notifier: false
    property bool reachedEnd: false
    property bool hasLoadedOnce: false
    property bool isCurrentTab: false
    property string cursor: ""
    property bool workerReady: false

    model: mdl

    signal notify(string what, int num)
    signal openDrawer(bool setDrawer)
    signal send(string notice)

    onIsCurrentTabChanged: {
        if (isCurrentTab && !hasLoadedOnce && workerReady) {
            if (debug) console.log("Lazy loading: " + title)
            loadData("prepend")
            hasLoadedOnce = true
        }
    }

    onWorkerReadyChanged: {
        console.log(title + " onWorkerReadyChanged: workerReady=" + workerReady + " isCurrentTab=" + isCurrentTab + " notifier=" + notifier + " hasLoadedOnce=" + hasLoadedOnce)
        // When worker becomes ready, trigger initial load if this is current tab or notifier
        if (workerReady && (isCurrentTab || notifier) && !hasLoadedOnce) {
            console.log(title + " triggering initial loadData")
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
            text: qsTr("Search")
            onClicked: {
                pageStack.push(Qt.resolvedUrl("../SearchPage.qml"))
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
        width: parent ? parent.width : 0
        // Only load component when model data is valid
        active: model !== undefined && model !== null && typeof model.id === "string" && model.id.length > 0
        sourceComponent: notifier ? notificationDelegate : postDelegate

        // Pass model data to loaded component
        property var itemModel: model
    }

    Component {
        id: postDelegate
        VisualContainer {
            // Access model through parent Loader with null guard
            property var model: parent ? parent.itemModel : null
        }
    }

    Component {
        id: notificationDelegate
        NotificationItem {
            // Access model through parent Loader with null guard
            property var model: parent ? parent.itemModel : null
        }
    }

    add: Transition {
        NumberAnimation { property: "opacity"; from: 0; to: 1.0; duration: 400 }
    }

    remove: Transition {
        NumberAnimation { property: "opacity"; from: 1.0; to: 0; duration: 400 }
    }

    onCountChanged: {
        if (debug) console.log("count changed on: " + title + " count=" + count)
        // Don't auto-load if:
        // - WorkerScript isn't ready yet
        // - Refresh is already in progress
        // - We've already loaded once (prevents spurious reloads during model updates)
        if (count === 0 && workerReady && !refreshInProgress && !hasLoadedOnce) {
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

        Component.onCompleted: {
            console.log(title + " WorkerScript.onCompleted - starting timer")
            // Delay to allow WorkerScript to fully initialize
            workerReadyTimer.start()
        }

        onMessage: {
            // Handle session refresh - persist new tokens to storage
            if (messageObject.refreshedSession) {
                console.log("Session was refreshed, saving new tokens")
                Logic.saveSession(messageObject.refreshedSession)
            }

            if (messageObject.error) {
                if (debug) console.log("Error: " + JSON.stringify(messageObject.error))
                loadStarted = false
                refreshResetTimer.restart()
                return
            }

            if (debug) console.log("onMessage: " + JSON.stringify(messageObject))

            if (messageObject.success) {
                loadStarted = false

                // Handle notifications - model updates happen here on UI thread
                // to avoid race conditions with WorkerScript
                if (messageObject.action === "getNotifications" && messageObject.items) {
                    updateNotificationModel(messageObject.items, messageObject.mode)
                }

                // Handle feed items when clearFirst was used - update model on UI thread
                // (WorkerScript can't safely call model.clear())
                if (messageObject.clearFirst && messageObject.items) {
                    updateFeedModel(messageObject.items)
                }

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

                // Delay refresh reset to allow model updates to settle
                refreshResetTimer.restart()
            }
        }
    }

    // Timer to delay WorkerScript readiness
    Timer {
        id: workerReadyTimer
        interval: 200
        repeat: false
        onTriggered: {
            console.log(title + " workerReadyTimer fired - setting workerReady=true")
            workerReady = true
        }
    }

    // Allow model updates to settle before clearing refresh guard.
    Timer {
        id: refreshResetTimer
        interval: 1
        repeat: false
        onTriggered: refreshInProgress = false
    }

    // Background refresh timer - only runs when app is active in foreground
    Timer {
        triggeredOnStart: false
        interval: {
            if (title === "Home") return 5 * 60 * 1000
            if (title === "Notifications") return 3 * 60 * 1000
            return 10 * 60 * 1000
        }
        running: workerReady && (isCurrentTab || notifier) && Qt.application.active
        repeat: true
        onTriggered: {
            if (debug) console.log(title + ' timer triggered')
            if (!loadStarted) loadData("prepend")
        }
    }

    function loadData(mode, clearFirst) {
        console.log('loadData called: ' + mode + " in " + title + " workerReady=" + workerReady + " clearFirst=" + (clearFirst || false))

        // Don't send messages before WorkerScript is ready
        if (!workerReady) {
            console.log('loadData skipped - worker not ready: ' + title)
            return
        }

        var p = {}

        // Copy params
        for (var key in params) {
            p[key] = params[key]
        }

        // Add cursor for pagination
        if (mode === "append" && cursor) {
            p.cursor = cursor
        }

        // Collect current IDs for deduplication (skip if clearing)
        if (!clearFirst) {
            var ids = []
            for (var i = 0; i < model.count; i++) {
                ids.push(model.get(i).id)
            }
            if (ids.length > 0) {
                p.ids = ids
            }
        }

        if (mode === "prepend") {
            refreshInProgress = true
        }

        var msg = {
            action: type,
            params: p,
            model: model,
            mode: mode,
            clearFirst: clearFirst || false,
            conf: Logic.conf
        }

        if (type !== "") {
            console.log(title + " sending message to worker: action=" + type + " params=" + JSON.stringify(p) + " clearFirst=" + (clearFirst || false))
            worker.sendMessage(msg)
            console.log(title + " message sent to worker")
        }
    }

    // Update feed model on UI thread (for feed switching when clearFirst is used)
    function updateFeedModel(items) {
        if (!items || items.length === 0) {
            console.log("updateFeedModel: no items to add")
            mdl.clear()
            return
        }

        console.log("updateFeedModel: clearing and adding " + items.length + " items")

        // Clear and rebuild on UI thread
        mdl.clear()
        for (var i = 0; i < items.length; i++) {
            mdl.append(items[i])
        }

        console.log("updateFeedModel: model now has " + mdl.count + " items")
    }

    // Pending notification items for deferred update
    property var pendingNotificationItems: null
    property string pendingNotificationMode: ""

    // Timer to defer notification model update (avoids synchronous binding issues)
    Timer {
        id: notificationUpdateTimer
        interval: 1
        repeat: false
        onTriggered: {
            performNotificationModelUpdate()
        }
    }

    // Update notification model on UI thread to avoid WorkerScript race conditions
    function updateNotificationModel(items, mode) {
        if (!items || items.length === 0) {
            console.log("updateNotificationModel: no items to add")
            return
        }

        console.log("updateNotificationModel: scheduling update for " + items.length + " items, mode=" + mode)

        // Store items and defer the actual update
        pendingNotificationItems = items
        pendingNotificationMode = mode
        notificationUpdateTimer.restart()
    }

    // Perform the actual model update (called from timer)
    function performNotificationModelUpdate() {
        var items = pendingNotificationItems
        var mode = pendingNotificationMode
        pendingNotificationItems = null
        pendingNotificationMode = ""

        if (!items || items.length === 0) {
            console.log("performNotificationModelUpdate: no items")
            return
        }

        console.log("performNotificationModelUpdate: " + items.length + " items, mode=" + mode)

        if (mode === "prepend") {
            // For prepend (refresh), clear and rebuild
            mdl.clear()
            for (var j = 0; j < items.length; j++) {
                mdl.append(items[j])
            }
        } else {
            // Build set of existing IDs for deduplication
            var existingIds = {}
            for (var i = 0; i < mdl.count; i++) {
                var item = mdl.get(i)
                if (item && item.id) {
                    existingIds[item.id] = true
                }
            }
            // For append, add new items at the end (skip duplicates)
            for (var k = 0; k < items.length; k++) {
                if (!existingIds[items[k].id]) {
                    mdl.append(items[k])
                }
            }
        }

        console.log("performNotificationModelUpdate: model now has " + mdl.count + " items")
    }
}
