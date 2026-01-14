/*
 * Bluesky.js - XRPC Client for Bluesky/AT Protocol
 * Handles HTTP requests, JWT authentication, and token refresh
 */

// Note: .pragma library removed to allow XMLHttpRequest callbacks in WorkerScript

var _host = "https://bsky.social";
var _accessJwt = "";
var _refreshJwt = "";
var _did = "";
var _handle = "";
var _sessionRefreshed = false;  // Flag to track if session was refreshed during request

// Configuration
function setHost(host) {
    _host = host.replace(/\/$/, ""); // Remove trailing slash
}

function getHost() {
    return _host;
}

function getDid() {
    return _did;
}

function getHandle() {
    return _handle;
}

function isLoggedIn() {
    return _accessJwt !== "" && _did !== "";
}

// Set session from stored credentials or login response
function setSession(session) {
    _accessJwt = session.accessJwt || "";
    _refreshJwt = session.refreshJwt || "";
    _did = session.did || "";
    _handle = session.handle || "";
}

function clearSession() {
    _accessJwt = "";
    _refreshJwt = "";
    _did = "";
    _handle = "";
}

function getSession() {
    return {
        accessJwt: _accessJwt,
        refreshJwt: _refreshJwt,
        did: _did,
        handle: _handle
    };
}

// Check if session was refreshed during the last request
function wasSessionRefreshed() {
    return _sessionRefreshed;
}

// Reset the session refresh flag (call after handling the refresh)
function clearSessionRefreshFlag() {
    _sessionRefreshed = false;
}

// Get refreshed session data if refresh occurred, otherwise null
function getRefreshedSession() {
    if (_sessionRefreshed) {
        return getSession();
    }
    return null;
}

// Check if JWT is expired (with 30 second buffer)
function isTokenExpired(jwt) {
    if (!jwt) return true;
    try {
        var parts = jwt.split('.');
        if (parts.length !== 3) return true;
        var payload = JSON.parse(Qt.atob(parts[1]));
        var exp = payload.exp * 1000; // Convert to milliseconds
        return Date.now() > (exp - 30000); // 30 second buffer
    } catch (e) {
        console.log("Error parsing JWT:", e);
        return true;
    }
}

// Core XRPC request function
function xrpc(method, endpoint, params, body, callback, skipAuth) {
    console.log("xrpc: " + method + " " + endpoint);
    var xhr = new XMLHttpRequest();

    // Build URL with query params for GET requests
    var url = _host + "/xrpc/" + endpoint;
    if (method === "GET" && params) {
        var queryParts = [];
        for (var key in params) {
            if (params[key] !== undefined && params[key] !== null) {
                if (Array.isArray(params[key])) {
                    // Handle array parameters (e.g., multiple values for same key)
                    for (var j = 0; j < params[key].length; j++) {
                        queryParts.push(encodeURIComponent(key) + "=" + encodeURIComponent(params[key][j]));
                    }
                } else {
                    queryParts.push(encodeURIComponent(key) + "=" + encodeURIComponent(params[key]));
                }
            }
        }
        if (queryParts.length > 0) {
            url += "?" + queryParts.join("&");
        }
    }

    // Use async request - callbacks work in harbour-tooter's WorkerScript
    xhr.open(method, url, true);
    xhr.setRequestHeader("Content-Type", "application/json");
    xhr.setRequestHeader("Connection", "close");

    // Add auth header if logged in and not skipping auth
    if (!skipAuth && _accessJwt) {
        xhr.setRequestHeader("Authorization", "Bearer " + _accessJwt);
    }

    // Set timeout to avoid hanging
    xhr.timeout = 30000;

    xhr.onreadystatechange = function() {
        if (xhr.readyState === 4) {
            console.log("xrpc " + endpoint + " done, status=" + xhr.status);
            var response = null;
            var error = null;

            try {
                if (xhr.responseText) {
                    response = JSON.parse(xhr.responseText);
                }
            } catch (e) {
                console.log("Error parsing response:", e);
            }

            if (xhr.status >= 200 && xhr.status < 300) {
                callback(response, null);
            } else {
                error = {
                    status: xhr.status,
                    error: response ? response.error : "Unknown error",
                    message: response ? response.message : "Request failed"
                };

                // Handle token expiration - attempt refresh
                // Bluesky returns 401 for unauthorized, or 400 with "ExpiredToken" error
                var isExpiredToken = (xhr.status === 401) ||
                    (xhr.status === 400 && response && response.error === "ExpiredToken");

                if (isExpiredToken && !skipAuth && _refreshJwt) {
                    console.log("Token expired, attempting refresh...");
                    refreshSession(function(success) {
                        if (success) {
                            // Retry original request with new token
                            xrpc(method, endpoint, params, body, callback, false);
                        } else {
                            callback(null, error);
                        }
                    });
                    return;
                }

                callback(null, error);
            }
        }
    };

    xhr.ontimeout = function() {
        console.log("xrpc " + endpoint + " timeout");
        callback(null, { status: 0, error: "Timeout", message: "Request timed out" });
    };

    xhr.onerror = function() {
        console.log("xrpc " + endpoint + " network error");
        callback(null, { status: 0, error: "NetworkError", message: "Network error" });
    };

    console.log("xrpc " + endpoint + " sending request...");
    xhr.send(method === "POST" && body ? JSON.stringify(body) : null);
    console.log("xrpc " + endpoint + " request sent");
}

// Convenience methods
function get(endpoint, params, callback) {
    xrpc("GET", endpoint, params, null, callback, false);
}

function post(endpoint, body, callback) {
    xrpc("POST", endpoint, null, body, callback, false);
}

// Authentication endpoints

function createSession(identifier, password, callback) {
    var body = {
        identifier: identifier,
        password: password
    };

    xrpc("POST", "com.atproto.server.createSession", null, body, function(response, error) {
        if (response && !error) {
            setSession(response);
        }
        callback(response, error);
    }, true); // Skip auth for login
}

function refreshSession(callback) {
    console.log("refreshSession: called");
    if (!_refreshJwt) {
        console.log("refreshSession: no refresh token");
        callback(false);
        return;
    }

    console.log("refreshSession: creating request to " + _host);
    var xhr = new XMLHttpRequest();
    xhr.open("POST", _host + "/xrpc/com.atproto.server.refreshSession", true);
    xhr.setRequestHeader("Content-Type", "application/json");
    xhr.setRequestHeader("Connection", "close");
    xhr.setRequestHeader("Authorization", "Bearer " + _refreshJwt);
    xhr.timeout = 30000;

    xhr.onreadystatechange = function() {
        if (xhr.readyState === 4) {
            console.log("refreshSession: done, status=" + xhr.status);
            if (xhr.status >= 200 && xhr.status < 300) {
                try {
                    var response = JSON.parse(xhr.responseText);
                    setSession(response);
                    _sessionRefreshed = true;  // Mark that session was refreshed
                    console.log("refreshSession: success, tokens updated");
                    callback(true);
                } catch (e) {
                    console.log("Error parsing refresh response:", e);
                    callback(false);
                }
            } else {
                console.log("Session refresh failed:", xhr.status);
                callback(false);
            }
        }
    };

    xhr.ontimeout = function() {
        console.log("refreshSession: timeout");
        callback(false);
    };

    xhr.onerror = function() {
        console.log("refreshSession: network error");
        callback(false);
    };

    console.log("refreshSession: sending request");
    xhr.send();
    console.log("refreshSession: request sent");
}

function deleteSession(callback) {
    post("com.atproto.server.deleteSession", {}, function(response, error) {
        clearSession();
        if (callback) callback(response, error);
    });
}

// Feed endpoints

function getTimeline(cursor, limit, callback) {
    var params = {
        limit: limit || 50
    };
    if (cursor) {
        params.cursor = cursor;
    }
    get("app.bsky.feed.getTimeline", params, callback);
}

function getPostThread(uri, depth, callback) {
    var params = {
        uri: uri,
        depth: depth || 10
    };
    get("app.bsky.feed.getPostThread", params, callback);
}

function getAuthorFeed(actor, cursor, limit, callback) {
    var params = {
        actor: actor,
        limit: limit || 50
    };
    if (cursor) {
        params.cursor = cursor;
    }
    get("app.bsky.feed.getAuthorFeed", params, callback);
}

function getPosts(uris, callback) {
    var params = {
        uris: uris
    };
    get("app.bsky.feed.getPosts", params, callback);
}

function getPopularFeed(cursor, limit, callback) {
    // Use the "Discover" feed generator from Bluesky
    var feedUri = "at://did:plc:z72i7hdynmk6r22z27h6tvur/app.bsky.feed.generator/whats-hot";
    var params = {
        feed: feedUri,
        limit: limit || 50
    };
    if (cursor) {
        params.cursor = cursor;
    }
    get("app.bsky.feed.getFeed", params, callback);
}

// Actor endpoints

function getProfile(actor, callback) {
    get("app.bsky.actor.getProfile", { actor: actor }, callback);
}

function getProfiles(actors, callback) {
    get("app.bsky.actor.getProfiles", { actors: actors }, callback);
}

// Notification endpoints

function listNotifications(cursor, limit, callback) {
    var params = {
        limit: limit || 50
    };
    if (cursor) {
        params.cursor = cursor;
    }
    get("app.bsky.notification.listNotifications", params, callback);
}

function updateSeenNotifications(callback) {
    post("app.bsky.notification.updateSeen", {
        seenAt: new Date().toISOString()
    }, callback);
}

function getUnreadCount(callback) {
    get("app.bsky.notification.getUnreadCount", {}, callback);
}

function getNotificationPreferences(callback) {
    get("app.bsky.notification.getPreferences", {}, callback);
}

// Get a single record by URI
function getRecord(uri, callback) {
    // Parse AT URI: at://did/collection/rkey
    var parts = uri.replace("at://", "").split("/");
    if (parts.length < 3) {
        callback(null, { error: "Invalid URI" });
        return;
    }
    var params = {
        repo: parts[0],
        collection: parts[1],
        rkey: parts[2]
    };
    get("com.atproto.repo.getRecord", params, callback);
}

// Record creation helpers

function createRecord(collection, record, callback) {
    var body = {
        repo: _did,
        collection: collection,
        record: record
    };
    post("com.atproto.repo.createRecord", body, callback);
}

function deleteRecord(collection, rkey, callback) {
    var body = {
        repo: _did,
        collection: collection,
        rkey: rkey
    };
    post("com.atproto.repo.deleteRecord", body, callback);
}

// Helper to extract rkey from AT URI
function extractRkey(uri) {
    var parts = uri.split("/");
    return parts[parts.length - 1];
}

// Post actions

function createPost(text, reply, quote, callback) {
    var record = {
        "$type": "app.bsky.feed.post",
        text: text,
        createdAt: new Date().toISOString()
    };

    // Add reply reference if replying
    if (reply) {
        record.reply = {
            root: reply.root,
            parent: reply.parent
        };
    }

    // Add quote embed if quoting
    if (quote && quote.uri && quote.cid) {
        record.embed = {
            "$type": "app.bsky.embed.record",
            record: {
                uri: quote.uri,
                cid: quote.cid
            }
        };
    }

    createRecord("app.bsky.feed.post", record, callback);
}

function deletePost(uri, callback) {
    var rkey = extractRkey(uri);
    deleteRecord("app.bsky.feed.post", rkey, callback);
}

function likePost(uri, cid, callback) {
    var record = {
        "$type": "app.bsky.feed.like",
        subject: {
            uri: uri,
            cid: cid
        },
        createdAt: new Date().toISOString()
    };
    createRecord("app.bsky.feed.like", record, callback);
}

function unlikePost(likeUri, callback) {
    var rkey = extractRkey(likeUri);
    deleteRecord("app.bsky.feed.like", rkey, callback);
}

function repost(uri, cid, callback) {
    var record = {
        "$type": "app.bsky.feed.repost",
        subject: {
            uri: uri,
            cid: cid
        },
        createdAt: new Date().toISOString()
    };
    createRecord("app.bsky.feed.repost", record, callback);
}

function unrepost(repostUri, callback) {
    var rkey = extractRkey(repostUri);
    deleteRecord("app.bsky.feed.repost", rkey, callback);
}

// Follow actions

function follow(did, callback) {
    var record = {
        "$type": "app.bsky.graph.follow",
        subject: did,
        createdAt: new Date().toISOString()
    };
    createRecord("app.bsky.graph.follow", record, callback);
}

function unfollow(followUri, callback) {
    var rkey = extractRkey(followUri);
    deleteRecord("app.bsky.graph.follow", rkey, callback);
}

// Search (basic)

function searchActors(query, cursor, limit, callback) {
    var params = {
        q: query,
        limit: limit || 25
    };
    if (cursor) {
        params.cursor = cursor;
    }
    get("app.bsky.actor.searchActors", params, callback);
}

function searchPosts(query, cursor, limit, callback) {
    var params = {
        q: query,
        limit: limit || 25
    };
    if (cursor) {
        params.cursor = cursor;
    }
    get("app.bsky.feed.searchPosts", params, callback);
}

// Mute/Block

function muteActor(did, callback) {
    post("app.bsky.graph.muteActor", { actor: did }, callback);
}

function unmuteActor(did, callback) {
    post("app.bsky.graph.unmuteActor", { actor: did }, callback);
}

function blockActor(did, callback) {
    var record = {
        "$type": "app.bsky.graph.block",
        subject: did,
        createdAt: new Date().toISOString()
    };
    createRecord("app.bsky.graph.block", record, callback);
}

function unblockActor(blockUri, callback) {
    var rkey = extractRkey(blockUri);
    deleteRecord("app.bsky.graph.block", rkey, callback);
}

// Preferences (for saved feeds)

function getPreferences(callback) {
    get("app.bsky.actor.getPreferences", {}, callback);
}

// Custom Feed

function getFeed(feedUri, cursor, limit, callback) {
    var params = {
        feed: feedUri,
        limit: limit || 50
    };
    if (cursor) {
        params.cursor = cursor;
    }
    get("app.bsky.feed.getFeed", params, callback);
}

// Feed Generator info

function getFeedGenerator(feedUri, callback) {
    get("app.bsky.feed.getFeedGenerator", { feed: feedUri }, callback);
}
