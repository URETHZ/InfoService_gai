#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QIcon>
#include <QQmlContext>
#include <qdebug.h>
#include <QQuickStyle>
#include "languageManager.h"

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    QQuickStyle::setStyle("Basic");

    // app.setWindowIcon(QIcon("/qml/images/authFrameImage/i5.svg")); - иконка
    //app.setWindowIcon(QIcon(":/qml/logo_gray.ico"));

    QQmlApplicationEngine engine;

    // Язык: движок нужен для retranslate(); стартовый язык - из settings.ini
    // (после входа его заменит язык из БД)
    LanguageManager::instance().setEngine(&engine);
    LanguageManager::instance().applyFromLocalSettings();

    QObject::connect(
        &engine,
        &QQmlApplicationEngine::objectCreationFailed,
        &app,
        []() { QCoreApplication::exit(-1); },
        Qt::QueuedConnection);
    engine.loadFromModule("Gai", "Main");

    return QGuiApplication::exec();
}
