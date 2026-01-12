# NOTICE:
#
# Application name defined in TARGET has a corresponding QML filename.
# If name defined in TARGET is changed, the following needs to be done
# to match new name:
#   - corresponding QML filename must be changed
#   - desktop icon filename must be changed
#   - desktop filename must be changed
#   - icon definition filename in desktop file must be changed
#   - translation filenames have to be changed

TARGET = harbour-skeeter

CONFIG += sailfishapp

QT += network sql

DEFINES += "APPVERSION=\\\"$${SPECVERSION}\\\""
DEFINES += "APPNAME=\\\"$${TARGET}\\\""

SOURCES += src/harbour-skeeter.cpp \
    src/blobuploader.cpp

HEADERS += src/blobuploader.h

DISTFILES += qml/harbour-skeeter.qml \
    qml/cover/CoverPage.qml \
    qml/pages/LoginPage.qml \
    qml/pages/MainPage.qml \
    qml/pages/ConversationPage.qml \
    qml/pages/ProfilePage.qml \
    qml/pages/ComposePage.qml \
    qml/pages/SettingsPage.qml \
    qml/pages/SearchPage.qml \
    qml/pages/ReaderPage.qml \
    qml/pages/components/VisualContainer.qml \
    qml/pages/components/MediaBlock.qml \
    qml/pages/components/MediaFullScreen.qml \
    qml/pages/components/VideoPlayer.qml \
    qml/pages/components/MyList.qml \
    qml/pages/components/NavigationPanel.qml \
    qml/pages/components/NotificationItem.qml \
    qml/lib/API.js \
    qml/lib/Bluesky.js \
    qml/lib/Worker.js \
    rpm/harbour-skeeter.changes \
    rpm/harbour-skeeter.spec \
    translations/*.ts \
    harbour-skeeter.desktop

SAILFISHAPP_ICONS = 86x86 108x108 128x128 172x172

# to disable building translations every time, comment out the
# following CONFIG line
CONFIG += sailfishapp_i18n

TRANSLATIONS += translations/harbour-skeeter.ts \
    translations/harbour-skeeter-fi.ts
