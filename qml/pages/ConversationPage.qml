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

        delegate: Item {
            id: threadDelegate
            width: parent.width
            height: postContainer.height

            // Highlight the main post
            Rectangle {
                visible: model.is_main_post === true
                anchors.fill: parent
                color: Theme.highlightBackgroundColor
                opacity: 0.15
            }

            // Thread depth indicator line
            Rectangle {
                visible: typeof model.thread_depth !== "undefined" && model.thread_depth > 0 && model.is_main_post !== true
                width: 2
                height: parent.height
                anchors.left: parent.left
                anchors.leftMargin: Theme.horizontalPageMargin
                color: Theme.secondaryHighlightColor
                opacity: 0.5
            }

            // Reuse VisualContainer for post display and interactions
            VisualContainer {
                id: postContainer
                width: parent.width
                property var model: threadDelegate.ListView.view.model.get(index)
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
}
