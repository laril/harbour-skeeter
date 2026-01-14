/*
 * Worker.js - Data parsing for Bluesky/AT Protocol
 * Runs in WorkerScript for non-blocking UI
 * Parses posts, notifications, and converts facets to HTML
 */

Qt.include("Bluesky.js")

var debug = true;
var loadImages = true;
var linkColor = "#1d9bf0"; // Default Bluesky blue, overridden by theme
var knownIdsSet = {};
var knownIdsCount = 0;

// Helper to send messages with refreshed session data if available
function sendWorkerMessage(msg) {
    // Check if session was refreshed during this request
    var refreshedSession = getRefreshedSession();
    if (refreshedSession) {
        msg.refreshedSession = refreshedSession;
        clearSessionRefreshFlag();
        console.log("Worker: Including refreshed session in response");
    }
    WorkerScript.sendMessage(msg);
}

// Helper to check if a post is a self-reply (same author as parent)
// Uses the items map to look up parent author if replyContext wasn't available
function isSelfThread(item, uriToItem) {
    if (!item.reply_parent_uri) return false;
    var parent = uriToItem[item.reply_parent_uri];
    if (!parent) return false;
    // Check if this post's author is the same as the parent's author
    return item.author_did === parent.author_did;
}

// Reorder self-threads so they appear in chronological order (oldest first)
// The API returns threads in reverse order (newest first), but reading order should be oldest first
// For threads > 3 posts, collapse middle posts (show first 2, "X more", and last post)
function reorderThreads(items) {
    if (!items || items.length < 2) return items;

    // Build a map of URI -> item for quick lookup
    var uriToItem = {};
    for (var i = 0; i < items.length; i++) {
        uriToItem[items[i].uri] = items[i];
    }

    // Find thread chains: consecutive self-replies
    // A thread chain is a sequence where each post replies to the previous one (same author)
    var result = [];
    var processed = {};

    for (var i = 0; i < items.length; i++) {
        var item = items[i];

        // Skip if already processed as part of a thread
        if (processed[item.uri]) continue;

        // Check if this is part of a self-thread chain
        // Use isSelfThread helper which checks parent author from our items map
        if (isSelfThread(item, uriToItem)) {
            // This post is part of a thread - collect the whole chain
            var chain = [];
            var current = item;

            // Walk up the chain collecting all posts
            while (current && isSelfThread(current, uriToItem)) {
                chain.push(current);
                processed[current.uri] = true;
                current = uriToItem[current.reply_parent_uri];
            }

            // Add the root of the chain (the first post, which isn't a self-reply or whose parent isn't in feed)
            if (current && !processed[current.uri]) {
                chain.push(current);
                processed[current.uri] = true;
            }

            // chain is now [newest, ..., oldest], reverse it for reading order
            chain.reverse();

            // Add thread position info and handle collapsing for long threads
            var collapsedCount = 0;
            if (chain.length > 3) {
                // For threads > 3 posts: show first 2, collapse middle, show last
                collapsedCount = chain.length - 3; // Number of hidden posts
            }

            for (var j = 0; j < chain.length; j++) {
                chain[j]['thread_position'] = j + 1;
                chain[j]['thread_total'] = chain.length;
                chain[j]['is_thread_start'] = (j === 0);
                chain[j]['is_thread_end'] = (j === chain.length - 1);
                chain[j]['is_collapsed'] = false;
                chain[j]['collapsed_count'] = 0;

                if (chain.length > 3) {
                    if (j >= 2 && j < chain.length - 1) {
                        // Middle posts (3rd to second-to-last) are collapsed
                        chain[j]['is_collapsed'] = true;
                    }
                    if (j === 1) {
                        // Second post shows the "X more posts" indicator
                        chain[j]['collapsed_count'] = collapsedCount;
                    }
                }
            }

            // Add the reordered chain to result
            for (var k = 0; k < chain.length; k++) {
                result.push(chain[k]);
            }
        } else {
            // Regular post or standalone self-reply (parent not in feed)
            processed[item.uri] = true;
            item['thread_position'] = 0;
            item['thread_total'] = 0;
            item['is_thread_start'] = false;
            item['is_thread_end'] = false;
            item['is_collapsed'] = false;
            item['collapsed_count'] = 0;
            result.push(item);
        }
    }

    if (debug && result.length !== items.length) {
        console.log("reorderThreads: input=" + items.length + " output=" + result.length);
    }

    return result;
}

// Common feed processing: parse posts, reorder threads, add to model, send response
function processFeedResponse(msg, response, error) {
    if (error) {
        sendWorkerMessage({ action: msg.action, success: false, error: error });
        return;
    }

    var items = [];
    if (response && response.feed) {
        for (var i = 0; i < response.feed.length; i++) {
            var feedItem = response.feed[i];
            var item = parsePost(feedItem.post, feedItem.reason, feedItem.reply);
            if (item) {
                items.push(item);
            }
        }
    }

    // Reorder self-threads for proper reading order (oldest first)
    items = reorderThreads(items);

    // If clearFirst is set, return items to main thread for UI-thread model update
    // (WorkerScript can't safely call model.clear())
    if (msg.clearFirst) {
        console.log("processFeedResponse: returning " + items.length + " items for UI-thread update");
        sendWorkerMessage({
            action: msg.action,
            success: true,
            cursor: response ? response.cursor : null,
            items: items,  // Send items back for main thread to handle
            itemsCount: items.length,
            mode: msg.mode,
            clearFirst: true
        });
        return;
    }

    // Normal case: add to model in worker
    if (msg.model && items.length) {
        addDataToModel(msg.model, msg.mode, items);
    }

    sendWorkerMessage({
        action: msg.action,
        success: true,
        cursor: response ? response.cursor : null,
        itemsCount: items.length,
        mode: msg.mode
    });
}

WorkerScript.onMessage = function(msg) {
    console.log("Worker received message: " + msg.action);
    if (debug) console.log("Action > " + msg.action);
    if (debug) console.log("Mode > " + msg.mode);

    msg.params = msg.params || {};

    // Reset dedupe state per request
    knownIdsSet = {};
    knownIdsCount = 0;

    // Build knownIds from params if provided
    if (msg.params.ids) {
        var idsArray = msg.params.ids;
        for (var k = 0; k < idsArray.length; k++) {
            knownIdsSet[idsArray[k]] = true;
        }
        knownIdsCount = idsArray.length;
    }

    var account = msg.conf && msg.conf.accounts ? msg.conf.accounts[msg.conf.activeAccount] : undefined;

    // Check logged-in status
    if (!account || !account.accessJwt) {
        console.log("Worker: Not logged in - account=" + JSON.stringify(account));
        return;
    }
    console.log("Worker: Account found - " + account.handle);

    // Load images setting
    if (typeof msg.conf['loadImages'] !== "undefined") {
        loadImages = msg.conf['loadImages'];
    }

    // Link color from theme
    if (typeof msg.conf['linkColor'] !== "undefined" && msg.conf['linkColor']) {
        linkColor = msg.conf['linkColor'];
    }

    // Initialize API
    setHost(account.service || "https://bsky.social");
    setSession(account);

    console.log("Worker: Routing action - " + msg.action);

    // Route actions
    switch (msg.action) {
    case "getTimeline":
        handleGetTimeline(msg);
        break;
    case "getNotifications":
        handleGetNotifications(msg);
        break;
    case "getPostThread":
        handleGetPostThread(msg);
        break;
    case "getAuthorFeed":
        handleGetAuthorFeed(msg);
        break;
    case "getPopularFeed":
        handleGetPopularFeed(msg);
        break;
    case "getProfile":
        handleGetProfile(msg);
        break;
    case "createPost":
        handleCreatePost(msg);
        break;
    case "likePost":
        handleLikePost(msg);
        break;
    case "unlikePost":
        handleUnlikePost(msg);
        break;
    case "repost":
        handleRepost(msg);
        break;
    case "unrepost":
        handleUnrepost(msg);
        break;
    case "deletePost":
        handleDeletePost(msg);
        break;
    case "searchActors":
        handleSearchActors(msg);
        break;
    case "searchPosts":
        handleSearchPosts(msg);
        break;
    case "muteActor":
        handleMuteActor(msg);
        break;
    case "unmuteActor":
        handleUnmuteActor(msg);
        break;
    case "blockActor":
        handleBlockActor(msg);
        break;
    case "unblockActor":
        handleUnblockActor(msg);
        break;
    case "getPreferences":
        handleGetPreferences(msg);
        break;
    case "getFeed":
        handleGetFeed(msg);
        break;
    case "getFeedGenerator":
        handleGetFeedGenerator(msg);
        break;
    default:
        if (debug) console.log("Unknown action: " + msg.action);
    }
};

function handleGetTimeline(msg) {
    console.log("Worker: handleGetTimeline called");
    getTimeline(msg.params.cursor, msg.params.limit || 50, function(response, error) {
        console.log("Worker: getTimeline callback - error=" + JSON.stringify(error));
        processFeedResponse(msg, response, error);
    });
}

function handleGetNotifications(msg) {
    listNotifications(msg.params.cursor, msg.params.limit || 50, function(response, error) {
        if (error) {
            sendWorkerMessage({ action: msg.action, success: false, error: error });
            return;
        }

        var items = [];
        var postUris = [];        // Direct post URIs
        var repostUris = [];      // Repost URIs that need resolution
        var repostUriToItems = {}; // Map repost URI to notification items

        if (response && response.notifications) {
            for (var i = 0; i < response.notifications.length; i++) {
                var item = parseNotification(response.notifications[i]);
                if (item) {
                    items.push(item);

                    // Collect subject URIs for like/repost notifications (including via-repost types)
                    var isLikeType = (item.type === 'like' || item.type === 'like-via-repost');
                    var isRepostType = (item.type === 'repost' || item.type === 'repost-via-repost');
                    if ((isLikeType || isRepostType) && item.subject_uri) {
                        // Check if this is a repost URI (needs resolution) or post URI (direct)
                        if (item.subject_uri.indexOf('/app.bsky.feed.repost/') !== -1) {
                            // This is a repost URI - need to resolve it first
                            if (!repostUriToItems[item.subject_uri]) {
                                repostUriToItems[item.subject_uri] = [];
                                repostUris.push(item.subject_uri);
                            }
                            repostUriToItems[item.subject_uri].push(item);
                        } else {
                            // This is a regular post URI
                            postUris.push(item.subject_uri);
                        }
                    }
                }
            }
        }

        // First resolve any repost URIs to their original post URIs
        if (repostUris.length > 0) {
            resolveRepostUris(repostUris, repostUriToItems, function(resolvedPostUris) {
                // Combine with direct post URIs
                var allPostUris = postUris.concat(resolvedPostUris);
                fetchPostsAndFinish(msg, items, response, allPostUris);
            });
        } else {
            fetchPostsAndFinish(msg, items, response, postUris);
        }
    });
}

// Resolve repost URIs to their original post URIs
function resolveRepostUris(repostUris, repostUriToItems, callback) {
    var resolvedPostUris = [];
    var pendingCount = repostUris.length;

    if (pendingCount === 0) {
        callback(resolvedPostUris);
        return;
    }

    for (var i = 0; i < repostUris.length; i++) {
        (function(repostUri) {
            getRecord(repostUri, function(recordResponse, recordError) {
                if (!recordError && recordResponse && recordResponse.value && recordResponse.value.subject) {
                    var originalPostUri = recordResponse.value.subject.uri;
                    // Update all notification items that referenced this repost
                    var notifItems = repostUriToItems[repostUri];
                    for (var j = 0; j < notifItems.length; j++) {
                        notifItems[j].subject_uri = originalPostUri;
                    }
                    resolvedPostUris.push(originalPostUri);
                }
                pendingCount--;
                if (pendingCount === 0) {
                    callback(resolvedPostUris);
                }
            });
        })(repostUris[i]);
    }
}

// Fetch post content and finish notification processing
function fetchPostsAndFinish(msg, items, response, postUris) {
    if (postUris.length === 0) {
        finishNotifications(msg, items, response);
        return;
    }

    // Build map of URI to items for updating
    var uriToItems = {};
    for (var i = 0; i < items.length; i++) {
        var item = items[i];
        if (item.subject_uri && postUris.indexOf(item.subject_uri) !== -1) {
            if (!uriToItems[item.subject_uri]) {
                uriToItems[item.subject_uri] = [];
            }
            uriToItems[item.subject_uri].push(item);
        }
    }

    // Dedupe URIs
    var uniqueUris = [];
    var seen = {};
    for (var j = 0; j < postUris.length; j++) {
        if (!seen[postUris[j]]) {
            seen[postUris[j]] = true;
            uniqueUris.push(postUris[j]);
        }
    }

    // Bluesky API limits to 25 URIs per request
    var urisToFetch = uniqueUris.slice(0, 25);
    getPosts(urisToFetch, function(postsResponse, postsError) {
        if (!postsError && postsResponse && postsResponse.posts) {
            // Merge post content into notifications
            for (var k = 0; k < postsResponse.posts.length; k++) {
                var post = postsResponse.posts[k];
                var uri = post.uri;
                if (uriToItems[uri]) {
                    var text = post.record && post.record.text ? post.record.text : '';
                    var notifItems = uriToItems[uri];
                    for (var l = 0; l < notifItems.length; l++) {
                        notifItems[l].subject_text = text;
                    }
                }
            }
        }

        finishNotifications(msg, items, response);
    });
}

function finishNotifications(msg, items, response) {
    // Get notification preferences from config
    var notifPrefs = msg.conf && msg.conf.notificationPrefs ? msg.conf.notificationPrefs : null;

    // Group notifications by subject_uri for likes and reposts
    var groupedItems = groupNotifications(items, notifPrefs);

    // IMPORTANT: Don't modify the model from WorkerScript for notifications
    // This causes race conditions with QML bindings. Instead, send the data back
    // and let QML update the model on the UI thread.

    sendWorkerMessage({
        action: msg.action,
        success: true,
        cursor: response ? response.cursor : null,
        items: groupedItems,  // Send items back to QML
        itemsCount: groupedItems.length,
        mode: msg.mode
    });
}

function groupNotifications(items, notifPrefs) {
    var grouped = [];
    var likeGroups = {}; // subject_uri -> array of notifications
    var repostGroups = {}; // subject_uri -> array of notifications

    // Check if via-repost notifications should be shown (default: show them)
    var showLikeViaRepost = !notifPrefs || !notifPrefs.likeViaRepost || notifPrefs.likeViaRepost.list !== false;
    var showRepostViaRepost = !notifPrefs || !notifPrefs.repostViaRepost || notifPrefs.repostViaRepost.list !== false;

    for (var i = 0; i < items.length; i++) {
        var item = items[i];

        // Handle like and like-via-repost (group together)
        if (item.type === 'like' || item.type === 'like-via-repost') {
            // Filter out like-via-repost if disabled in preferences
            if (item.type === 'like-via-repost' && !showLikeViaRepost) {
                continue;
            }
            // Group all likes by subject_uri (use 'unknown' if no subject_uri)
            var likeKey = item.subject_uri || 'unknown_' + i;
            if (!likeGroups[likeKey]) {
                likeGroups[likeKey] = [];
            }
            likeGroups[likeKey].push(item);
        } else if (item.type === 'repost' || item.type === 'repost-via-repost') {
            // Filter out repost-via-repost if disabled in preferences
            if (item.type === 'repost-via-repost' && !showRepostViaRepost) {
                continue;
            }
            // Group all reposts by subject_uri (use 'unknown' if no subject_uri)
            var repostKey = item.subject_uri || 'unknown_' + i;
            if (!repostGroups[repostKey]) {
                repostGroups[repostKey] = [];
            }
            repostGroups[repostKey].push(item);
        } else {
            // Non-groupable notifications go directly to result
            grouped.push(item);
        }
    }

    // Process like groups
    for (var likeUri in likeGroups) {
        if (likeGroups.hasOwnProperty(likeUri)) {
            var likeGroup = likeGroups[likeUri];
            grouped.push(createGroupedNotification(likeGroup, 'like'));
        }
    }

    // Process repost groups
    for (var repostUri in repostGroups) {
        if (repostGroups.hasOwnProperty(repostUri)) {
            var repostGroup = repostGroups[repostUri];
            grouped.push(createGroupedNotification(repostGroup, 'repost'));
        }
    }

    // Sort by date (newest first)
    grouped.sort(function(a, b) {
        return new Date(b.created_at) - new Date(a.created_at);
    });

    return grouped;
}

function createGroupedNotification(notifications, type) {
    // Use the first notification as the base
    var first = notifications[0];
    var item = {
        id: first.id || '',
        uri: first.uri || '',
        cid: first.cid || '',
        type: type || '',
        created_at: first.created_at,
        is_read: first.is_read === true,
        section: first.section,
        subject_uri: first.subject_uri || '',
        subject_text: first.subject_text || '',
        content: first.content || '',
        author_did: first.author_did || '',
        author_handle: first.author_handle || '',
        author_display_name: first.author_display_name || '',
        author_avatar: first.author_avatar || '',
        typeIcon: first.typeIcon || '',
        attachments: first.attachments || [],
        // Default grouping fields
        is_grouped: false,
        group_count: 1,
        additional_authors_json: '[]'
    };

    // If multiple people, add group info
    if (notifications.length > 1) {
        item.is_grouped = true;
        item.group_count = notifications.length;
        // Collect additional authors (up to 3 more) - store as JSON string for ListModel compatibility
        var additionalAuthors = [];
        for (var i = 1; i < notifications.length && i < 4; i++) {
            additionalAuthors.push({
                did: notifications[i].author_did || '',
                handle: notifications[i].author_handle || '',
                display_name: notifications[i].author_display_name || '',
                avatar: notifications[i].author_avatar || ''
            });
        }
        item.additional_authors_json = JSON.stringify(additionalAuthors);
        // Use the most recent date
        for (var j = 1; j < notifications.length; j++) {
            if (new Date(notifications[j].created_at) > new Date(item.created_at)) {
                item.created_at = notifications[j].created_at;
            }
        }
    }

    return item;
}

function handleGetPostThread(msg) {
    getPostThread(msg.params.uri, msg.params.depth || 10, function(response, error) {
        if (error) {
            sendWorkerMessage({ action: msg.action, success: false, error: error });
            return;
        }

        var thread = parseThread(response.thread);

        if (msg.model && thread.items.length) {
            // Clear and add all thread items
            msg.model.clear();
            for (var i = 0; i < thread.items.length; i++) {
                msg.model.append(thread.items[i]);
            }
            msg.model.sync();
        }

        sendWorkerMessage({
            action: msg.action,
            success: true,
            mainPostIndex: thread.mainPostIndex,
            itemsCount: thread.items.length
        });
    });
}

function handleGetAuthorFeed(msg) {
    getAuthorFeed(msg.params.actor, msg.params.cursor, msg.params.limit || 50, function(response, error) {
        processFeedResponse(msg, response, error);
    });
}

function handleGetPopularFeed(msg) {
    getPopularFeed(msg.params.cursor, msg.params.limit || 50, function(response, error) {
        processFeedResponse(msg, response, error);
    });
}

function handleGetProfile(msg) {
    getProfile(msg.params.actor, function(response, error) {
        if (error) {
            sendWorkerMessage({ action: msg.action, success: false, error: error });
            return;
        }

        var profile = parseProfile(response);
        sendWorkerMessage({
            action: msg.action,
            success: true,
            profile: profile
        });
    });
}

function handleCreatePost(msg) {
    createPost(msg.params.text, msg.params.reply, msg.params.quote, function(response, error) {
        if (error) {
            sendWorkerMessage({ action: msg.action, success: false, error: error });
            return;
        }

        sendWorkerMessage({
            action: msg.action,
            success: true,
            uri: response.uri,
            cid: response.cid
        });
    });
}

function handleLikePost(msg) {
    likePost(msg.params.uri, msg.params.cid, function(response, error) {
        sendWorkerMessage({
            action: msg.action,
            success: !error,
            uri: response ? response.uri : null,
            targetUri: msg.params.uri,
            error: error
        });
    });
}

function handleUnlikePost(msg) {
    unlikePost(msg.params.likeUri, function(response, error) {
        sendWorkerMessage({
            action: msg.action,
            success: !error,
            targetUri: msg.params.targetUri,
            error: error
        });
    });
}

function handleRepost(msg) {
    repost(msg.params.uri, msg.params.cid, function(response, error) {
        sendWorkerMessage({
            action: msg.action,
            success: !error,
            uri: response ? response.uri : null,
            targetUri: msg.params.uri,
            error: error
        });
    });
}

function handleUnrepost(msg) {
    unrepost(msg.params.repostUri, function(response, error) {
        sendWorkerMessage({
            action: msg.action,
            success: !error,
            targetUri: msg.params.targetUri,
            error: error
        });
    });
}

function handleDeletePost(msg) {
    deletePost(msg.params.uri, function(response, error) {
        sendWorkerMessage({
            action: msg.action,
            success: !error,
            uri: msg.params.uri,
            error: error
        });
    });
}

function handleSearchActors(msg) {
    searchActors(msg.params.query, msg.params.cursor, msg.params.limit || 30, function(response, error) {
        if (error) {
            sendWorkerMessage({
                action: msg.action,
                success: false,
                error: error
            });
            return;
        }

        var actors = response.actors || [];
        var items = [];

        for (var i = 0; i < actors.length; i++) {
            var actor = actors[i];
            items.push({
                did: actor.did,
                handle: actor.handle,
                display_name: actor.displayName || actor.handle,
                avatar: loadImages ? (actor.avatar || '') : '',
                description: actor.description || '',
                is_following: actor.viewer && actor.viewer.following ? actor.viewer.following : ''
            });
        }

        // Add to model
        if (msg.model) {
            msg.model.sync();
            for (var j = 0; j < items.length; j++) {
                msg.model.append(items[j]);
            }
            msg.model.sync();
        }

        sendWorkerMessage({
            action: msg.action,
            success: true,
            cursor: response.cursor || ''
        });
    });
}

function handleSearchPosts(msg) {
    searchPosts(msg.params.query, msg.params.cursor, msg.params.limit || 30, function(response, error) {
        if (error) {
            sendWorkerMessage({
                action: msg.action,
                success: false,
                error: error
            });
            return;
        }

        var posts = response.posts || [];
        var items = [];

        for (var i = 0; i < posts.length; i++) {
            var parsed = parsePost(posts[i], null, null);
            if (parsed) {
                items.push(parsed);
            }
        }

        // Add to model
        if (msg.model) {
            msg.model.sync();
            for (var j = 0; j < items.length; j++) {
                msg.model.append(items[j]);
            }
            msg.model.sync();
        }

        sendWorkerMessage({
            action: msg.action,
            success: true,
            cursor: response.cursor || ''
        });
    });
}

function handleMuteActor(msg) {
    muteActor(msg.params.did, function(response, error) {
        sendWorkerMessage({
            action: msg.action,
            success: !error,
            did: msg.params.did,
            error: error
        });
    });
}

function handleUnmuteActor(msg) {
    unmuteActor(msg.params.did, function(response, error) {
        sendWorkerMessage({
            action: msg.action,
            success: !error,
            did: msg.params.did,
            error: error
        });
    });
}

function handleBlockActor(msg) {
    blockActor(msg.params.did, function(response, error) {
        sendWorkerMessage({
            action: msg.action,
            success: !error,
            did: msg.params.did,
            uri: response && response.uri ? response.uri : '',
            error: error
        });
    });
}

function handleUnblockActor(msg) {
    unblockActor(msg.params.blockUri, function(response, error) {
        sendWorkerMessage({
            action: msg.action,
            success: !error,
            did: msg.params.did,
            error: error
        });
    });
}

function handleGetPreferences(msg) {
    getPreferences(function(response, error) {
        if (error) {
            sendWorkerMessage({
                action: msg.action,
                success: false,
                error: error
            });
            return;
        }

        // Extract saved feeds from preferences
        var savedFeeds = [];
        if (response && response.preferences) {
            for (var i = 0; i < response.preferences.length; i++) {
                var pref = response.preferences[i];
                if (pref.$type === 'app.bsky.actor.defs#savedFeedsPrefV2') {
                    // V2 format: array of {type, value, pinned}
                    if (pref.items) {
                        for (var j = 0; j < pref.items.length; j++) {
                            var item = pref.items[j];
                            if (item.type === 'feed') {
                                savedFeeds.push({
                                    uri: item.value,
                                    pinned: item.pinned === true
                                });
                            }
                        }
                    }
                } else if (pref.$type === 'app.bsky.actor.defs#savedFeedsPref') {
                    // V1 format: pinned and saved arrays
                    if (pref.pinned) {
                        for (var k = 0; k < pref.pinned.length; k++) {
                            savedFeeds.push({
                                uri: pref.pinned[k],
                                pinned: true
                            });
                        }
                    }
                    if (pref.saved) {
                        for (var l = 0; l < pref.saved.length; l++) {
                            // Skip if already in pinned
                            var alreadyAdded = false;
                            for (var m = 0; m < savedFeeds.length; m++) {
                                if (savedFeeds[m].uri === pref.saved[l]) {
                                    alreadyAdded = true;
                                    break;
                                }
                            }
                            if (!alreadyAdded) {
                                savedFeeds.push({
                                    uri: pref.saved[l],
                                    pinned: false
                                });
                            }
                        }
                    }
                }
            }
        }

        sendWorkerMessage({
            action: msg.action,
            success: true,
            savedFeeds: savedFeeds
        });
    });
}

function handleGetFeed(msg) {
    console.log("handleGetFeed: feedUri=" + msg.params.feedUri);
    getFeed(msg.params.feedUri, msg.params.cursor, msg.params.limit || 50, function(response, error) {
        console.log("handleGetFeed callback: error=" + (error ? JSON.stringify(error) : "none") + " items=" + (response && response.feed ? response.feed.length : 0));
        processFeedResponse(msg, response, error);
    });
}

function handleGetFeedGenerator(msg) {
    getFeedGenerator(msg.params.feedUri, function(response, error) {
        if (error) {
            sendWorkerMessage({
                action: msg.action,
                success: false,
                error: error
            });
            return;
        }

        var feed = null;
        if (response && response.view) {
            var view = response.view;
            feed = {
                uri: view.uri,
                cid: view.cid,
                did: view.did,
                displayName: view.displayName || '',
                description: view.description || '',
                avatar: loadImages ? (view.avatar || '') : '',
                likeCount: view.likeCount || 0,
                creator: view.creator ? {
                    did: view.creator.did,
                    handle: view.creator.handle,
                    displayName: view.creator.displayName || view.creator.handle
                } : null
            };
        }

        sendWorkerMessage({
            action: msg.action,
            success: true,
            feed: feed
        });
    });
}

// Parse a Bluesky post into our model format
function parsePost(post, reason, replyContext) {
    if (!post) return null;

    var item = {};

    // Identity
    item['id'] = post.uri;
    item['uri'] = post.uri;
    item['cid'] = post.cid;
    item['type'] = 'post';

    // Author
    item['author_did'] = post.author.did;
    item['author_handle'] = post.author.handle;
    item['author_display_name'] = post.author.displayName || post.author.handle;
    item['author_avatar'] = loadImages ? (post.author.avatar || '') : '';

    // Content
    item['text'] = post.record ? post.record.text : '';
    item['content'] = renderFacets(item['text'], post.record ? post.record.facets : []);
    item['created_at'] = new Date(post.record ? post.record.createdAt : post.indexedAt);
    item['indexed_at'] = post.indexedAt;

    // Engagement
    item['like_count'] = post.likeCount || 0;
    item['repost_count'] = post.repostCount || 0;
    item['reply_count'] = post.replyCount || 0;
    item['is_liked'] = post.viewer && post.viewer.like ? post.viewer.like : '';
    item['is_reposted'] = post.viewer && post.viewer.repost ? post.viewer.repost : '';

    // Section for grouping by date
    item['section'] = getDate(item['created_at']);

    // Reply context
    if (post.record && post.record.reply) {
        item['reply_parent_uri'] = post.record.reply.parent.uri;
        item['reply_parent_cid'] = post.record.reply.parent.cid || '';
        item['reply_root_uri'] = post.record.reply.root.uri;
        item['reply_root_cid'] = post.record.reply.root.cid || '';
    } else {
        item['reply_parent_uri'] = '';
        item['reply_parent_cid'] = '';
        item['reply_root_uri'] = '';
        item['reply_root_cid'] = '';
    }

    // Reply parent info (if provided in feed)
    if (replyContext && replyContext.parent) {
        item['reply_parent_author_did'] = replyContext.parent.author ? replyContext.parent.author.did : '';
        item['reply_parent_author_handle'] = replyContext.parent.author ? replyContext.parent.author.handle : '';
        item['reply_parent_author_display_name'] = replyContext.parent.author ? (replyContext.parent.author.displayName || replyContext.parent.author.handle) : '';
    } else {
        item['reply_parent_author_did'] = '';
        item['reply_parent_author_handle'] = '';
        item['reply_parent_author_display_name'] = '';
    }

    // Self-thread detection: is this post part of a thread by the same author?
    item['is_self_thread'] = item['reply_parent_author_did'] !== '' &&
                              item['reply_parent_author_did'] === item['author_did'];

    // Repost reason
    if (reason && reason.$type === 'app.bsky.feed.defs#reasonRepost') {
        item['type'] = 'repost';
        item['repost_by_did'] = reason.by.did;
        item['repost_by_handle'] = reason.by.handle;
        item['repost_by_display_name'] = reason.by.displayName || reason.by.handle;
        item['repost_at'] = new Date(reason.indexedAt);
    } else {
        item['repost_by_did'] = '';
        item['repost_by_handle'] = '';
        item['repost_by_display_name'] = '';
        item['repost_at'] = null;
    }

    // Media attachments
    item['attachments'] = [];
    if (post.embed) {
        item['attachments'] = parseEmbed(post.embed);
    }

    // Quote post
    item['quote_uri'] = '';
    item['quote_cid'] = '';
    item['quote_text'] = '';
    item['quote_author_handle'] = '';
    item['quote_author_display_name'] = '';
    item['quote_author_avatar'] = '';
    if (post.embed && post.embed.$type === 'app.bsky.embed.record#view') {
        var quotedRecord = post.embed.record;
        if (quotedRecord && quotedRecord.$type === 'app.bsky.embed.record#viewRecord') {
            item['quote_uri'] = quotedRecord.uri || '';
            item['quote_cid'] = quotedRecord.cid || '';
            item['quote_text'] = quotedRecord.value ? quotedRecord.value.text : '';
            if (quotedRecord.author) {
                item['quote_author_handle'] = quotedRecord.author.handle || '';
                item['quote_author_display_name'] = quotedRecord.author.displayName || quotedRecord.author.handle || '';
                item['quote_author_avatar'] = loadImages ? (quotedRecord.author.avatar || '') : '';
            }
        }
    }

    // Link preview card
    item['card_url'] = '';
    item['card_title'] = '';
    item['card_description'] = '';
    item['card_image'] = '';
    if (post.embed && post.embed.$type === 'app.bsky.embed.external#view') {
        var external = post.embed.external;
        if (external) {
            item['card_url'] = external.uri || '';
            item['card_title'] = external.title || '';
            item['card_description'] = external.description || '';
            item['card_image'] = loadImages ? (external.thumb || '') : '';
        }
    }

    return item;
}

// Parse embed content (images, external links, quotes)
function parseEmbed(embed) {
    var attachments = [];

    if (!embed) return attachments;

    // Images
    if (embed.$type === 'app.bsky.embed.images#view') {
        for (var i = 0; i < embed.images.length; i++) {
            var img = embed.images[i];
            attachments.push({
                id: i.toString(),
                type: 'image',
                url: img.fullsize || img.thumb,
                preview_url: loadImages ? img.thumb : '',
                description: img.alt || ''
            });
        }
    }

    // Video
    if (embed.$type === 'app.bsky.embed.video#view') {
        attachments.push({
            id: '0',
            type: 'video',
            url: embed.playlist || '',  // HLS playlist URL
            preview_url: loadImages ? (embed.thumbnail || '') : '',
            description: embed.alt || '',
            aspect_ratio: embed.aspectRatio ? (embed.aspectRatio.width / embed.aspectRatio.height) : 1.78
        });
    }

    // Record with media (quote + images/video)
    if (embed.$type === 'app.bsky.embed.recordWithMedia#view') {
        if (embed.media) {
            attachments = attachments.concat(parseEmbed(embed.media));
        }
    }

    return attachments;
}

// Parse a notification
function parseNotification(notif) {
    if (!notif) return null;

    var item = {
        id: notif.uri + ':' + notif.indexedAt,
        uri: notif.uri || '',
        cid: notif.cid || '',
        type: notif.reason || '',
        created_at: new Date(notif.indexedAt),
        is_read: notif.isRead === true,
        section: getDate(notif.indexedAt),
        attachments: [],
        // Default all string fields to empty strings
        author_did: '',
        author_handle: '',
        author_display_name: '',
        author_avatar: '',
        subject_uri: '',
        subject_text: '',
        content: '',
        typeIcon: '',
        // Grouping defaults
        is_grouped: false,
        group_count: 1,
        additional_authors_json: '[]'
    };

    // Author of the notification action
    if (notif.author) {
        item['author_did'] = notif.author.did || '';
        item['author_handle'] = notif.author.handle || '';
        item['author_display_name'] = notif.author.displayName || notif.author.handle || '';
        item['author_avatar'] = loadImages ? (notif.author.avatar || '') : '';
    }

    // Subject (the post being liked/reposted/replied to)
    if (notif.record) {
        // For replies/mentions, record is the new post
        if (notif.reason === 'reply' || notif.reason === 'mention' || notif.reason === 'quote') {
            item['subject_uri'] = notif.uri || '';
            item['subject_text'] = notif.record.text || '';
            item['content'] = renderFacets(item['subject_text'], notif.record.facets || []);
        }
    }

    // For likes/reposts (including via-repost), reasonSubject is the target post (top-level field)
    if (notif.reasonSubject) {
        item['subject_uri'] = notif.reasonSubject;
    }

    // Type icons
    switch (notif.reason) {
    case 'like':
    case 'like-via-repost':
        item['typeIcon'] = 'image://theme/icon-s-favorite';
        break;
    case 'repost':
    case 'repost-via-repost':
        item['typeIcon'] = 'image://theme/icon-s-retweet';
        break;
    case 'follow':
        item['typeIcon'] = '../../images/icon-s-follow.svg';
        break;
    case 'mention':
    case 'reply':
        item['typeIcon'] = 'image://theme/icon-s-alarm';
        break;
    case 'quote':
        item['typeIcon'] = 'image://theme/icon-s-edit';
        break;
    default:
        item['typeIcon'] = 'image://theme/icon-s-sailfish';
    }

    return item;
}

// Parse a thread structure
function parseThread(thread, depth) {
    depth = depth || 0;
    var items = [];
    var mainPostIndex = 0;

    if (!thread) return { items: items, mainPostIndex: mainPostIndex };

    // Parse parent first (recursively)
    if (thread.parent && thread.parent.$type === 'app.bsky.feed.defs#threadViewPost') {
        var parentResult = parseThread(thread.parent, depth + 1);
        items = items.concat(parentResult.items);
    }

    // Parse main post
    if (thread.post) {
        mainPostIndex = items.length;
        var mainPost = parsePost(thread.post);
        if (mainPost) {
            mainPost['thread_depth'] = depth;
            mainPost['is_main_post'] = (depth === 0);
            items.push(mainPost);
        }
    }

    // Parse replies
    if (thread.replies) {
        for (var i = 0; i < thread.replies.length; i++) {
            var reply = thread.replies[i];
            if (reply.$type === 'app.bsky.feed.defs#threadViewPost') {
                var replyResult = parseThread(reply, depth + 1);
                items = items.concat(replyResult.items);
            }
        }
    }

    return { items: items, mainPostIndex: mainPostIndex };
}

// Parse profile data
function parseProfile(data) {
    if (!data) return null;

    return {
        did: data.did,
        handle: data.handle,
        display_name: data.displayName || data.handle,
        description: data.description || '',
        avatar: loadImages ? (data.avatar || '') : '',
        banner: loadImages ? (data.banner || '') : '',
        followers_count: data.followersCount || 0,
        following_count: data.followsCount || 0,
        posts_count: data.postsCount || 0,
        is_following: data.viewer && data.viewer.following ? data.viewer.following : '',
        is_followed_by: data.viewer && data.viewer.followedBy ? data.viewer.followedBy : '',
        is_muted: data.viewer && data.viewer.muted ? true : false,
        blocking_uri: data.viewer && data.viewer.blocking ? data.viewer.blocking : '',
        created_at: data.createdAt ? new Date(data.createdAt) : null
    };
}

// Convert facets to HTML
// Facets are rich text annotations (mentions, links, tags)
function renderFacets(text, facets) {
    if (!text) return '';
    if (!facets || facets.length === 0) {
        return escapeHtml(text);
    }

    // Sort facets by start index (descending) for safe replacement
    facets.sort(function(a, b) {
        return b.index.byteStart - a.index.byteStart;
    });

    // Convert text to byte array for accurate slicing
    var encoder = {
        // Simple UTF-8 byte length calculation
        byteLength: function(str) {
            var len = 0;
            for (var i = 0; i < str.length; i++) {
                var code = str.charCodeAt(i);
                if (code < 0x80) len += 1;
                else if (code < 0x800) len += 2;
                else if (code < 0xD800 || code >= 0xE000) len += 3;
                else { len += 4; i++; } // Surrogate pair
            }
            return len;
        },
        // Get character index from byte index
        charIndexFromByte: function(str, byteIndex) {
            var bytes = 0;
            for (var i = 0; i < str.length; i++) {
                if (bytes >= byteIndex) return i;
                var code = str.charCodeAt(i);
                if (code < 0x80) bytes += 1;
                else if (code < 0x800) bytes += 2;
                else if (code < 0xD800 || code >= 0xE000) bytes += 3;
                else { bytes += 4; i++; }
            }
            return str.length;
        }
    };

    var result = text;

    for (var i = 0; i < facets.length; i++) {
        var facet = facets[i];
        var startChar = encoder.charIndexFromByte(text, facet.index.byteStart);
        var endChar = encoder.charIndexFromByte(text, facet.index.byteEnd);

        var before = result.substring(0, startChar);
        var content = result.substring(startChar, endChar);
        var after = result.substring(endChar);

        var replacement = escapeHtml(content);

        // Process features - use inline style for link color since QML linkColor is unreliable
        var linkStyle = 'style="color:' + linkColor + ';text-decoration:none"';
        for (var j = 0; j < facet.features.length; j++) {
            var feature = facet.features[j];

            if (feature.$type === 'app.bsky.richtext.facet#mention') {
                replacement = '<a href="mention://' + feature.did + '" ' + linkStyle + '>' + escapeHtml(content) + '</a>';
            } else if (feature.$type === 'app.bsky.richtext.facet#link') {
                replacement = '<a href="' + escapeHtml(feature.uri) + '" ' + linkStyle + '>' + escapeHtml(content) + '</a>';
            } else if (feature.$type === 'app.bsky.richtext.facet#tag') {
                replacement = '<a href="tag://' + escapeHtml(feature.tag) + '" ' + linkStyle + '>' + escapeHtml(content) + '</a>';
            }
        }

        result = before + replacement + after;
        // Update text for next iteration's byte calculations
        text = before + content + after;
    }

    // Convert newlines to <br>
    result = result.replace(/\n/g, '<br>');

    return result;
}

// HTML escape helper
function escapeHtml(text) {
    if (!text) return '';
    return text
        .replace(/&/g, '&amp;')
        .replace(/</g, '&lt;')
        .replace(/>/g, '&gt;')
        .replace(/"/g, '&quot;')
        .replace(/'/g, '&#039;');
}

// Get date for section grouping
function getDate(dateInput) {
    var ts = new Date(dateInput);
    return new Date(ts.getFullYear(), ts.getMonth(), ts.getDate(), 0, 0, 0);
}

// Add items to model with deduplication and gap detection
function addDataToModel(model, mode, items, insertIndex) {
    var length = items.length;
    var addedCount = 0;

    if (debug) console.log("addDataToModel: " + length + " items, mode=" + mode + ", knownIds=" + knownIdsCount);

    // No existing items - just add all
    if (knownIdsCount < 1) {
        if (mode === "append") {
            for (var i = 0; i < length; i++) {
                model.append(items[i]);
            }
        } else if (mode === "prepend") {
            for (var i = length - 1; i >= 0; i--) {
                model.insert(0, items[i]);
            }
        }
        model.sync();
        return;
    }

    if (mode === "append") {
        for (var i = 0; i < length; i++) {
            if (!knownIdsSet[items[i]["id"]]) {
                model.append(items[i]);
                addedCount++;
            } else {
                if (debug) console.log("Skipped (known): " + items[i]["id"]);
            }
        }
        if (debug) console.log("Added " + addedCount + " of " + length + " items");
    } else if (mode === "prepend") {
        // Gap detection: check if any new items overlap with existing items
        var hasOverlap = false;
        for (var j = 0; j < length; j++) {
            if (knownIdsSet[items[j]["id"]]) {
                hasOverlap = true;
                break;
            }
        }

        if (!hasOverlap && length > 0) {
            // Gap detected - new posts don't connect to existing posts
            // Clear model and start fresh to avoid discontinuous timeline
            console.log("Gap detected in feed - clearing model and refreshing");
            model.clear();
            for (var k = 0; k < length; k++) {
                model.append(items[k]);
            }
        } else {
            // Normal prepend - add new items at the top
            for (var i = length - 1; i >= 0; i--) {
                if (!knownIdsSet[items[i]["id"]]) {
                    model.insert(0, items[i]);
                }
            }
        }
    }
    model.sync();
}
