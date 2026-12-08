#include "languageManager.h"

#include <QCoreApplication>
#include <QDir>
#include <QLocale>
#include <QJSEngine>
#include <QQmlEngine>
#include <QSettings>
#include <QStandardPaths>
#include <QTranslator>
#include <QDebug>

namespace {
const QString kSourceLanguage = QStringLiteral("ru"); // язык строк в исходниках
}

LanguageManager &LanguageManager::instance()
{
    static LanguageManager inst;
    return inst;
}

LanguageManager *LanguageManager::create(QQmlEngine *, QJSEngine *)
{
    QJSEngine::setObjectOwnership(&instance(), QJSEngine::CppOwnership);
    return &instance();
}

bool LanguageManager::apply(const QString &languageRaw)
{
    const QString language = languageRaw.trimmed().toLower();
    if (language.isEmpty())
        return false;

    // Уже включён - ничего не делаем
    if (language == m_language && (language == kSourceLanguage || m_translator))
        return true;

    QTranslator *next = nullptr;
    if (language != kSourceLanguage) {
        next = new QTranslator(this);
        // qt_add_translations(... RESOURCE_PREFIX /translations) кладёт файлы в :/translations/
        const QString name = QStringLiteral("gai_%1.qm").arg(language);
        const QStringList candidates = {
            QStringLiteral(":/translations/") + name,
            QStringLiteral(":/i18n/") + name,
            QStringLiteral(":/") + name,
        };
        bool ok = false;
        for (const QString &path : candidates) {
            if (next->load(path)) { ok = true; break; }
        }
        if (!ok) {
            // последняя попытка: поиск по префиксу в :/translations
            ok = next->load(QLocale(language), QStringLiteral("gai"), QStringLiteral("_"),
                            QStringLiteral(":/translations"));
        }
        if (!ok) {
            qWarning() << "LanguageManager: нет перевода для языка" << language
                       << "- в ресурсах :/translations лежит:"
                       << QDir(QStringLiteral(":/translations")).entryList()
                       << "; в корне ресурсов:" << QDir(QStringLiteral(":/")).entryList();
            delete next;
            return false;
        }
        if (next->isEmpty())
            qWarning() << "LanguageManager: файл перевода" << language << "пустой";
    }

    if (m_translator) {
        QCoreApplication::removeTranslator(m_translator);
        delete m_translator;
        m_translator = nullptr;
    }
    if (next) {
        QCoreApplication::installTranslator(next);
        m_translator = next;
    }

    m_language = language;
    qInfo() << "LanguageManager: язык переключён на" << language;
    if (m_engine)
        m_engine->retranslate(); // перечитать все qsTr() в QML
    emit languageChanged();
    return true;
}

void LanguageManager::applyFromLocalSettings()
{
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::AppConfigLocation);
    QSettings s(dir + QStringLiteral("/settings.ini"), QSettings::IniFormat);
    const QString lang = s.value(QStringLiteral("user/language")).toString();
    if (!lang.isEmpty())
        apply(lang);
}
