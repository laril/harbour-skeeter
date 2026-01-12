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

## Reference Project

harbour-tooter (Mastodon client) at `../harbour-tooter/` serves as the template for UI patterns and Sailfish conventions.
