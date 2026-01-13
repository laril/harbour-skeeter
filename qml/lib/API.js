/*
 * API.js - State management and session storage for Bluesky client
 * Handles database persistence, event mediator, and ListModels
 */

.pragma library
.import QtQuick.LocalStorage 2.0 as LS

var db = LS.LocalStorage.openDatabaseSync("skeeter", "", "harbour-skeeter", 100000);
var conf = {};

// Event mediator for pub/sub communication
var mediator = (function() {
    var subscribe = function(channel, fn) {
        if (!mediator.channels[channel]) mediator.channels[channel] = [];
        mediator.channels[channel].push({ context: this, callback: fn });
        return this;
    };

    var publish = function(channel) {
        if (!mediator.channels[channel]) return false;
        var args = Array.prototype.slice.call(arguments, 1);
        for (var i = 0, l = mediator.channels[channel].length; i < l; i++) {
            var subscription = mediator.channels[channel][i];
            subscription.callback.apply(subscription.context, args);
        }
        return this;
    };

    return {
        channels: {},
        publish: publish,
        subscribe: subscribe,
        installTo: function(obj) {
            obj.subscribe = subscribe;
            obj.publish = publish;
        }
    };
}());

// Account management
function getActiveAccount() {
    return conf.accounts && conf.accounts[conf.activeAccount] ? conf.accounts[conf.activeAccount] : {};
}

function setActiveAccount(index) {
    var account = conf.accounts[index];
    conf.activeAccount = index;
    clearModels();
}

function hasActiveSession() {
    var account = getActiveAccount();
    return account && account.accessJwt && account.did;
}

// Database initialization
var init = function() {
    console.log("db.version: " + db.version);
    if (db.version === '') {
        db.transaction(function(tx) {
            tx.executeSql('CREATE TABLE IF NOT EXISTS settings ('
                          + ' key TEXT UNIQUE, '
                          + ' value TEXT '
                          + ');');
        });
        db.changeVersion('', '0.1', function(tx) {});
    }
    db.transaction(function(tx) {
        var rs = tx.executeSql('SELECT * FROM settings;');
        console.log("READING CONF FROM DB");
        for (var i = 0; i < rs.rows.length; i++) {
            console.log(rs.rows.item(i).key + " \t > \t " + rs.rows.item(i).value);
            conf[rs.rows.item(i).key] = JSON.parse(rs.rows.item(i).value);
        }
        console.log("END OF READING");
        mediator.publish('confLoaded', { loaded: true });
    });
};

function saveData() {
    console.log("SAVING CONF TO DB");
    db.transaction(function(tx) {
        for (var key in conf) {
            if (conf.hasOwnProperty(key)) {
                console.log(key + "\t>\t" + JSON.stringify(conf[key]));
                if (typeof conf[key] === "object" && conf[key] === null) {
                    tx.executeSql('DELETE FROM settings WHERE key=? ', [key]);
                } else {
                    tx.executeSql('INSERT OR REPLACE INTO settings (key, value) VALUES (?, ?) ', [key, JSON.stringify(conf[key])]);
                }
            }
        }
        console.log("END OF SAVING");
    });
}

// Save session to database
function saveSession(session) {
    if (!conf.accounts) {
        conf.accounts = [];
    }

    // Check if account already exists
    var existingIndex = -1;
    var existingService = "https://bsky.social";
    for (var i = 0; i < conf.accounts.length; i++) {
        if (conf.accounts[i].did === session.did) {
            existingIndex = i;
            // Preserve existing service URL (for custom PDS users)
            existingService = conf.accounts[i].service || existingService;
            break;
        }
    }

    var accountData = {
        did: session.did,
        handle: session.handle,
        accessJwt: session.accessJwt,
        refreshJwt: session.refreshJwt,
        service: session.service || existingService,
        login: true
    };

    if (existingIndex >= 0) {
        conf.accounts[existingIndex] = accountData;
        conf.activeAccount = existingIndex;
    } else {
        conf.accounts.push(accountData);
        conf.activeAccount = conf.accounts.length - 1;
    }

    saveData();
}

function clearSession() {
    if (conf.accounts && conf.activeAccount !== undefined) {
        conf.accounts[conf.activeAccount] = {};
    }
    saveData();
    clearModels();
}

// ListModels for timelines
Qt.include("Bluesky.js");

var modelTLhome = Qt.createQmlObject('import QtQuick 2.0; ListModel { dynamicRoles: true }', Qt.application, 'InternalQmlObject');
var modelTLdiscover = Qt.createQmlObject('import QtQuick 2.0; ListModel { dynamicRoles: true }', Qt.application, 'InternalQmlObject');
var modelTLnotifications = Qt.createQmlObject('import QtQuick 2.0; ListModel { dynamicRoles: true }', Qt.application, 'InternalQmlObject');
var modelTLprofile = Qt.createQmlObject('import QtQuick 2.0; ListModel { dynamicRoles: true }', Qt.application, 'InternalQmlObject');
var modelTLsearch = Qt.createQmlObject('import QtQuick 2.0; ListModel { dynamicRoles: true }', Qt.application, 'InternalQmlObject');

function clearModels() {
    var models = [modelTLhome, modelTLdiscover, modelTLnotifications, modelTLprofile, modelTLsearch];
    for (var i = 0; i < models.length; i++) {
        models[i].clear();
    }
}

// Notification generator for system notifications
var notificationGenerator = function(item) {
    var notification;
    switch (item.urgency) {
    case "normal":
        notification = Qt.createQmlObject('import org.nemomobile.notifications 1.0; Notification { category: "x-harbour.skeeter.activity"; appName: "Skeeter"; itemCount: 1; remoteActions: [ { "name": "default", "displayName": "Open", "icon": "icon-s-certificates", "service": "org.harbour.skeeter", "path": "/", "iface": "org.harbour.skeeter", "method": "openapp", "arguments": [ "' + item.service + '", "' + item.key + '" ] }]; urgency: Notification.Normal; }', Qt.application, 'InternalQmlObject');
        break;
    case "critical":
        notification = Qt.createQmlObject('import org.nemomobile.notifications 1.0; Notification { appName: "Skeeter"; itemCount: 1; remoteActions: [ { "name": "default", "displayName": "Open", "icon": "icon-s-certificates", "service": "org.harbour.skeeter", "path": "/", "iface": "org.harbour.skeeter", "method": "openapp", "arguments": [ "' + item.service + '", "' + item.key + '" ] }]; urgency: Notification.Critical; }', Qt.application, 'InternalQmlObject');
        break;
    default:
        notification = Qt.createQmlObject('import org.nemomobile.notifications 1.0; Notification { category: "x-harbour.skeeter.activity"; appName: "Skeeter"; itemCount: 1; remoteActions: [ { "name": "default", "displayName": "Open", "icon": "icon-s-certificates", "service": "org.harbour.skeeter", "path": "/", "iface": "org.harbour.skeeter", "method": "openapp", "arguments": [ "' + item.service + '", "' + item.key + '" ] }]; urgency: Notification.Low; }', Qt.application, 'InternalQmlObject');
    }

    notification.timestamp = item.timestamp;
    notification.summary = item.summary;
    notification.body = item.body;
    if (item.previewBody)
        notification.previewBody = item.previewBody;
    else
        notification.previewBody = item.body;
    if (item.previewSummary)
        notification.previewSummary = item.previewSummary;
    else
        notification.previewSummary = item.summary;
    if (notification.replacesId) { notification.replacesId = 0; }
    notification.publish();
};

var notifier = function(item) {
    var msg;
    switch (item.type) {
    case "like":
        msg = {
            urgency: "normal",
            timestamp: item.created_at,
            summary: (item.author_display_name !== "" ? item.author_display_name : '@' + item.author_handle) + ' liked your post',
            body: item.subject_text || '',
            service: 'post',
            key: item.subject_uri || ''
        };
        break;

    case "follow":
        msg = {
            urgency: "critical",
            timestamp: item.created_at,
            summary: (item.author_display_name !== "" ? item.author_display_name : '@' + item.author_handle),
            body: 'followed you',
            service: 'profile',
            key: item.author_did
        };
        break;

    case "repost":
        msg = {
            urgency: "low",
            timestamp: item.created_at,
            summary: (item.author_display_name !== "" ? item.author_display_name : '@' + item.author_handle) + ' reposted',
            body: item.subject_text || '',
            service: 'post',
            key: item.subject_uri || ''
        };
        break;

    case "reply":
    case "mention":
        msg = {
            urgency: "critical",
            timestamp: item.created_at,
            summary: (item.author_display_name !== "" ? item.author_display_name : '@' + item.author_handle) + ' mentioned you',
            body: item.subject_text || '',
            previewBody: (item.author_display_name !== "" ? item.author_display_name : '@' + item.author_handle) + ': ' + (item.subject_text || ''),
            service: 'post',
            key: item.subject_uri || ''
        };
        break;

    case "quote":
        msg = {
            urgency: "normal",
            timestamp: item.created_at,
            summary: (item.author_display_name !== "" ? item.author_display_name : '@' + item.author_handle) + ' quoted you',
            body: item.subject_text || '',
            service: 'post',
            key: item.subject_uri || ''
        };
        break;

    default:
        return;
    }
    notificationGenerator(msg);
};

var api;

/**
 * Parse a Bluesky AT URI
 * Returns: { type: "post"|"profile"|"unknown", data: {...} }
 *
 * AT URI format: at://did:plc:xxx/collection/rkey
 * or: at://handle/collection/rkey
 */
function parseAtUri(uri) {
    if (!uri || typeof uri !== "string") {
        return { type: "unknown", uri: uri };
    }

    if (uri.indexOf("at://") !== 0) {
        return { type: "unknown", uri: uri };
    }

    var parts = uri.substring(5).split("/"); // Remove "at://"
    if (parts.length < 1) {
        return { type: "unknown", uri: uri };
    }

    var actor = parts[0]; // DID or handle
    var collection = parts.length > 1 ? parts[1] : null;
    var rkey = parts.length > 2 ? parts[2] : null;

    if (!collection) {
        // Just an actor reference
        return {
            type: "profile",
            actor: actor,
            uri: uri
        };
    }

    if (collection === "app.bsky.feed.post") {
        return {
            type: "post",
            actor: actor,
            rkey: rkey,
            uri: uri
        };
    }

    return { type: "unknown", uri: uri };
}
