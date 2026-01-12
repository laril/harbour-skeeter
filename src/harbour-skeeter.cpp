#ifdef QT_QML_DEBUG
#include <QtQuick>
#endif

#include <sailfishapp.h>
#include <QQuickView>
#include <QScopedPointer>
#include <QGuiApplication>
#include <QQmlEngine>

int main(int argc, char *argv[])
{
    QScopedPointer<QGuiApplication> app(SailfishApp::application(argc, argv));
    QScopedPointer<QQuickView> view(SailfishApp::createView());

    QQmlEngine* engine = view->engine();
    QObject::connect(engine, SIGNAL(quit()), app.data(), SLOT(quit()));

    view->setSource(SailfishApp::pathTo("qml/harbour-skeeter.qml"));
    view->show();

    return app->exec();
}
