# Claude Code Guidelines for Harbour-Skeeter

## QML/JavaScript Limitations

### No ES6 Methods
The QML JavaScript engine (Qt 5.x) uses an older ECMAScript version. **Do not use ES6+ methods:**

```javascript
// BAD - will fail at runtime
string.startsWith("http")
string.endsWith(".png")
array.includes(item)
array.find(fn)
Object.assign()
template `literals`
let/const (use var)
arrow functions (use function())

// GOOD - use older alternatives
string.indexOf("http") === 0
string.indexOf(".png") === string.length - 4
array.indexOf(item) !== -1
// loop manually for find
for (var key in obj) { target[key] = obj[key] }
"string " + variable
var x = 1
function(x) { return x }
```

### Qt.atob() for Base64
Use `Qt.atob()` instead of `atob()` for base64 decoding.

## Sailfish SDK Build Files

### Required Files
```
project/
├── harbour-appname.pro      # qmake project file
├── harbour-appname.desktop  # App launcher + Sailjail permissions
├── rpm/
│   ├── harbour-appname.spec # RPM build spec
│   └── harbour-appname.changes
├── src/
│   └── harbour-appname.cpp  # C++ main entry
├── icons/
│   ├── 86x86/harbour-appname.png
│   ├── 108x108/harbour-appname.png
│   ├── 128x128/harbour-appname.png
│   └── 172x172/harbour-appname.png
├── translations/
│   └── harbour-appname.ts
└── qml/
    └── harbour-appname.qml  # Must match TARGET name
```

### .pro File Essentials
```qmake
TARGET = harbour-appname
CONFIG += sailfishapp
QT += network sql  # Add modules as needed
SAILFISHAPP_ICONS = 86x86 108x108 128x128 172x172
```

### .desktop Sailjail Permissions
```ini
[X-Sailjail]
Permissions=Internet  # Comma-separated: Internet,Audio,UserDirs,etc
```

### Minimal C++ Main
```cpp
#include <sailfishapp.h>
#include <QQuickView>
#include <QGuiApplication>

int main(int argc, char *argv[]) {
    QScopedPointer<QGuiApplication> app(SailfishApp::application(argc, argv));
    QScopedPointer<QQuickView> view(SailfishApp::createView());
    view->setSource(SailfishApp::pathTo("qml/harbour-appname.qml"));
    view->show();
    return app->exec();
}
```

## Bluesky/AT Protocol Notes

### Authentication
- Uses app passwords (not main password)
- JWT tokens: accessJwt (short-lived) + refreshJwt (long-lived)
- Token refresh: `com.atproto.server.refreshSession`

### API Endpoints
- Base: `https://bsky.social/xrpc/`
- Login: `com.atproto.server.createSession`
- Timeline: `app.bsky.feed.getTimeline`
- Post thread: `app.bsky.feed.getPostThread`
- Create post: `com.atproto.repo.createRecord`
- Like/Repost: createRecord with appropriate collection type

### Rich Text (Facets)
Bluesky uses "facets" for rich text - byte-indexed annotations for mentions, links, tags. Must convert to HTML for display. Byte indices require UTF-8 aware slicing.

## QML Model/Delegate Patterns

### ListModel vs Array in Repeater
When using a Repeater with a ListModel, access properties via `model.xxx`:
```qml
Repeater {
    model: someListModel
    delegate: Item {
        property string myUrl: model.url || ""  // Use model.xxx
        // NOT modelData.url - that's for JS arrays only
    }
}
```

### Undefined-to-bool Warnings
Always check types before accessing properties:
```qml
// BAD - warns if reply_parent_author_handle is undefined
visible: model && model.reply_parent_author_handle.length > 0

// GOOD - explicit type check
visible: model && typeof model.reply_parent_author_handle === "string" && model.reply_parent_author_handle.length > 0
```

### RichText Link Colors
For Labels with `textFormat: Text.RichText`, use `linkColor`:
```qml
Label {
    textFormat: Text.RichText
    text: "<a href='...'>link</a>"
    linkColor: Theme.highlightColor  // Silica theme color for links
    onLinkActivated: Qt.openUrlExternally(link)
}
```

## Code Style

### Avoid Repetition (DRY)
Extract common patterns into helper functions. For example, feed processing logic should be in a shared function rather than duplicated across timeline, discover, and profile handlers.

```javascript
// GOOD - shared helper
function processFeedResponse(msg, response, error) { /* ... */ }

function handleGetTimeline(msg) {
    getTimeline(params, function(response, error) {
        processFeedResponse(msg, response, error);
    });
}

// BAD - duplicated code in each handler
function handleGetTimeline(msg) {
    getTimeline(params, function(response, error) {
        // 30 lines of parsing/processing duplicated everywhere
    });
}
```

## Thread Reordering Algorithm

Social media APIs typically return posts in reverse chronological order (newest first). When a user posts a thread (multiple consecutive replies to themselves), the posts appear in wrong reading order. This algorithm reorders self-threads for proper reading flow.

### Detection Logic
A "self-thread" is a chain of posts where each post replies to the previous one, all by the same author:
```
Post C (newest) → replies to B → by @user
Post B          → replies to A → by @user
Post A (oldest) → root post    → by @user
```

### Algorithm Steps
1. **Parse posts** with parent author info:
   ```javascript
   item['author_did'] = post.author.did;
   item['reply_parent_uri'] = post.record.reply.parent.uri;
   item['reply_parent_author_did'] = replyContext.parent.author.did;
   item['is_self_thread'] = item['reply_parent_author_did'] === item['author_did'];
   ```

2. **Build URI lookup map** for O(1) parent lookups:
   ```javascript
   var uriToItem = {};
   for (var i = 0; i < items.length; i++) {
       uriToItem[items[i].uri] = items[i];
   }
   ```

3. **Walk thread chains** from newest to oldest:
   ```javascript
   var chain = [];
   var current = item;
   while (current && current.is_self_thread && uriToItem[current.reply_parent_uri]) {
       chain.push(current);
       current = uriToItem[current.reply_parent_uri];
   }
   chain.push(current); // Add root post
   chain.reverse();     // [oldest, ..., newest]
   ```

4. **Add position metadata** for UI display:
   ```javascript
   item['thread_position'] = j + 1;  // 1, 2, 3...
   item['thread_total'] = chain.length;
   item['is_thread_start'] = (j === 0);
   item['is_thread_end'] = (j === chain.length - 1);
   ```

### Mastodon Adaptation (harbour-tooter)
The same approach applies with different field names:
- `account_id` instead of `author_did`
- `in_reply_to_id` / `in_reply_to_account_id` for reply detection
- Parent author info may need separate API call if not in feed response

## Reference Project

harbour-tooter (Mastodon client) at `../harbour-tooter/` serves as the template for UI patterns and Sailfish conventions.
