import QtQuick 2.0
import Sailfish.Silica 1.0
import "../lib/API.js" as Logic
import "../lib/Bluesky.js" as Bluesky

Page {
    id: loginPage

    property bool debug: false
    property bool isLoading: false

    allowedOrientations: Orientation.All

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        VerticalScrollDecorator {}

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingMedium

            PageHeader {
                title: qsTr("Login to Bluesky")
            }

            SectionHeader {
                text: qsTr("Account")
            }

            TextField {
                id: serviceField
                width: parent.width
                label: qsTr("Service (default: bsky.social)")
                placeholderText: "https://bsky.social"
                text: "https://bsky.social"
                inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoAutoUppercase
                EnterKey.iconSource: "image://theme/icon-m-enter-next"
                EnterKey.onClicked: handleField.focus = true
            }

            TextField {
                id: handleField
                width: parent.width
                label: qsTr("Handle or Email")
                placeholderText: qsTr("yourname.bsky.social or email")
                inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
                EnterKey.iconSource: "image://theme/icon-m-enter-next"
                EnterKey.onClicked: passwordField.focus = true
            }

            PasswordField {
                id: passwordField
                width: parent.width
                label: qsTr("App Password")
                placeholderText: qsTr("xxxx-xxxx-xxxx-xxxx")
                EnterKey.enabled: handleField.text.length > 0 && passwordField.text.length > 0 && !isLoading
                EnterKey.iconSource: "image://theme/icon-m-enter-accept"
                EnterKey.onClicked: doLogin()
            }

            Button {
                id: loginButton
                text: isLoading ? qsTr("Logging in...") : qsTr("Login")
                anchors.horizontalCenter: parent.horizontalCenter
                enabled: handleField.text.length > 0 && passwordField.text.length > 0 && !isLoading
                onClicked: doLogin()
            }

            Label {
                id: errorLabel
                width: parent.width - 2 * Theme.horizontalPageMargin
                anchors.horizontalCenter: parent.horizontalCenter
                color: Theme.errorColor
                wrapMode: Text.WordWrap
                visible: text.length > 0
                horizontalAlignment: Text.AlignHCenter
            }

            SectionHeader {
                text: qsTr("About App Passwords")
            }

            Label {
                text: qsTr("For security, Bluesky uses App Passwords instead of your main password.\n\n1. Go to Settings in the Bluesky app or website\n2. Navigate to 'App Passwords'\n3. Create a new app password\n4. Enter it above\n\nApp passwords can be revoked anytime without changing your main password.")
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.highlightColor
                wrapMode: Text.WordWrap
                width: parent.width - 2 * Theme.horizontalPageMargin
                anchors.horizontalCenter: parent.horizontalCenter
            }
        }
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: isLoading
    }

    function doLogin() {
        if (isLoading) return;

        errorLabel.text = "";
        isLoading = true;

        var service = serviceField.text.trim();
        if (!service) {
            service = "https://bsky.social";
        }
        if (service.indexOf("http") !== 0) {
            service = "https://" + service;
        }

        var identifier = handleField.text.trim();
        var password = passwordField.text;

        if (debug) console.log("Logging in to " + service + " as " + identifier);

        Bluesky.setHost(service);
        Bluesky.createSession(identifier, password, function(response, error) {
            isLoading = false;

            if (error) {
                if (debug) console.log("Login error: " + JSON.stringify(error));
                if (error.message) {
                    errorLabel.text = error.message;
                } else if (error.error) {
                    errorLabel.text = error.error;
                } else {
                    errorLabel.text = qsTr("Login failed. Please check your credentials.");
                }
                return;
            }

            if (debug) console.log("Login successful: " + response.handle);

            // Save session
            var session = {
                did: response.did,
                handle: response.handle,
                accessJwt: response.accessJwt,
                refreshJwt: response.refreshJwt,
                service: service
            };
            Logic.saveSession(session);

            // Navigate to main page
            pageStack.clear();
            pageStack.push(Qt.resolvedUrl("MainPage.qml"));
        });
    }
}
