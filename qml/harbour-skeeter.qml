/*
 * Harbour Skeeter - Bluesky client for Sailfish OS
 * Copyright (C) 2024
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 */

import QtQuick 2.0
import Sailfish.Silica 1.0
import "pages"
import "./lib/API.js" as Logic
import "./lib/Bluesky.js" as Bluesky

ApplicationWindow {
    id: appWindow

    allowedOrientations: defaultAllowedOrientations
    cover: Qt.resolvedUrl("cover/CoverPage.qml")

    // Global properties
    property real fontScale: 1.0
    property bool openLinksInReader: false

    Component.onCompleted: {
        var obj = {}
        Logic.mediator.installTo(obj)

        obj.subscribe('confLoaded', function() {
            console.log('Configuration loaded')

            // Initialize accounts array if needed
            if (!Logic.conf['accounts']) {
                Logic.conf['accounts'] = []
            }

            // Set link color from theme for rich text rendering
            Logic.conf['linkColor'] = Theme.highlightColor.toString()

            // Load font scale preference
            if (typeof Logic.conf['fontScale'] !== "undefined") {
                appWindow.fontScale = Logic.conf['fontScale']
            }

            // Load reader mode preference
            if (typeof Logic.conf['openLinksInReader'] !== "undefined") {
                appWindow.openLinksInReader = Logic.conf['openLinksInReader']
            }

            // Check for existing session
            var account = Logic.getActiveAccount()

            if (account && account.accessJwt && account.did) {
                console.log("Found existing session for: " + account.handle)

                // Set up Bluesky client
                Bluesky.setHost(account.service || "https://bsky.social")
                Bluesky.setSession(account)

                // Proceed directly with existing tokens
                // Token refresh will happen automatically on 401 errors in the worker
                // Note: We don't refresh here to avoid race condition - refresh tokens are single-use
                console.log("Proceeding to MainPage with existing session")
                pageStack.push(Qt.resolvedUrl("./pages/MainPage.qml"))

                // Fetch notification preferences in background
                Bluesky.getNotificationPreferences(function(response, error) {
                    if (response && response.preferences) {
                        console.log("Notification preferences loaded")
                        Logic.conf['notificationPrefs'] = response.preferences
                    } else {
                        console.log("Failed to load notification preferences, using defaults")
                    }
                })
            } else {
                console.log("No existing session, showing login")
                pageStack.push(Qt.resolvedUrl("./pages/LoginPage.qml"))
            }
        })

        Logic.init()
    }

    Component.onDestruction: {
        Logic.saveData()
    }
}
