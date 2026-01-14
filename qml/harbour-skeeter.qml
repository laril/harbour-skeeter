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

                // Fetch saved feeds in background
                fetchSavedFeeds()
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

    // Fetch user's saved feeds from preferences
    function fetchSavedFeeds() {
        Bluesky.getPreferences(function(response, error) {
            if (error) {
                console.log("Failed to load preferences: " + JSON.stringify(error))
                return
            }

            var savedFeeds = []
            if (response && response.preferences) {
                for (var i = 0; i < response.preferences.length; i++) {
                    var pref = response.preferences[i]
                    if (pref.$type === 'app.bsky.actor.defs#savedFeedsPrefV2') {
                        // V2 format
                        if (pref.items) {
                            for (var j = 0; j < pref.items.length; j++) {
                                var item = pref.items[j]
                                if (item.type === 'feed') {
                                    savedFeeds.push({
                                        uri: item.value,
                                        pinned: item.pinned === true
                                    })
                                }
                            }
                        }
                    } else if (pref.$type === 'app.bsky.actor.defs#savedFeedsPref') {
                        // V1 format
                        if (pref.pinned) {
                            for (var k = 0; k < pref.pinned.length; k++) {
                                savedFeeds.push({
                                    uri: pref.pinned[k],
                                    pinned: true
                                })
                            }
                        }
                        if (pref.saved) {
                            for (var l = 0; l < pref.saved.length; l++) {
                                var alreadyAdded = false
                                for (var m = 0; m < savedFeeds.length; m++) {
                                    if (savedFeeds[m].uri === pref.saved[l]) {
                                        alreadyAdded = true
                                        break
                                    }
                                }
                                if (!alreadyAdded) {
                                    savedFeeds.push({
                                        uri: pref.saved[l],
                                        pinned: false
                                    })
                                }
                            }
                        }
                    }
                }
            }

            // Filter out whats-hot feed (already shown as hard-coded "What's Hot" button)
            var filteredFeeds = []
            for (var n = 0; n < savedFeeds.length; n++) {
                if (savedFeeds[n].uri.indexOf("whats-hot") === -1) {
                    filteredFeeds.push(savedFeeds[n])
                }
            }

            console.log("Saved feeds loaded: " + filteredFeeds.length + " (filtered from " + savedFeeds.length + ")")
            Logic.conf['savedFeeds'] = filteredFeeds

            // Fetch feed metadata for display names
            if (filteredFeeds.length > 0) {
                fetchFeedMetadata(filteredFeeds)
            }
        })
    }

    // Fetch metadata for saved feeds (display names, etc.)
    function fetchFeedMetadata(feeds) {
        var feedsWithMeta = []
        var pending = feeds.length

        for (var i = 0; i < feeds.length; i++) {
            (function(feed, index) {
                Bluesky.getFeedGenerator(feed.uri, function(response, error) {
                    if (!error && response && response.view) {
                        feedsWithMeta[index] = {
                            uri: feed.uri,
                            pinned: feed.pinned,
                            displayName: response.view.displayName || '',
                            description: response.view.description || '',
                            avatar: response.view.avatar || ''
                        }
                    } else {
                        // Keep basic info on error
                        feedsWithMeta[index] = feed
                    }

                    pending--
                    if (pending === 0) {
                        // All fetched, update config
                        Logic.conf['savedFeeds'] = feedsWithMeta
                        console.log("Feed metadata loaded for " + feedsWithMeta.length + " feeds")
                        Logic.mediator.publish('savedFeedsLoaded', feedsWithMeta)
                    }
                })
            })(feeds[i], i)
        }
    }
}
