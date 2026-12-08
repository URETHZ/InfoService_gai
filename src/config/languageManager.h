#pragma once

#include <QObject>
#include <QString>
#include <QtQml/qqmlregistration.h>

class QQmlEngine;
class QJSEngine;
class QTranslator;

// Переключение языка интерфейса.
// Исходные строки в коде написаны на русском (sourcelanguage="ru_RU"), поэтому для "ru"
// переводчик не нужен. Для остальных языков из ресурсов грузится :/translations/gai_<lang>.qm.
// QTranslator ставится на QCoreApplication, поэтому действует и на DLL-модули (tr() в libs/),
// а engine->retranslate() обновляет все qsTr() в QML.
class LanguageManager : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

    Q_PROPERTY(QString language READ language NOTIFY languageChanged)

public:
    static LanguageManager &instance();                              // для C++
    static LanguageManager *create(QQmlEngine *, QJSEngine *);       // для QML

    void setEngine(QQmlEngine *engine) { m_engine = engine; }
    QString language() const { return m_language; }

    // Применить язык ("ru" | "en" | ...). false - если перевода нет (язык остаётся прежним).
    Q_INVOKABLE bool apply(const QString &language);

    // Язык из settings.ini (зеркало user/language) - чтобы экран входа открылся
    // на языке, выбранном при прошлом входе.
    void applyFromLocalSettings();

signals:
    void languageChanged();

private:
    explicit LanguageManager(QObject *parent = nullptr) : QObject(parent) {}

    QQmlEngine *m_engine = nullptr;
    QTranslator *m_translator = nullptr;
    QString m_language = QStringLiteral("ru");
};
