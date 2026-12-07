#ifndef ABOUTBACKEND_H
#define ABOUTBACKEND_H

#include <QObject>
#include <QString>
#include <QtGlobal>
#include "moduleAPI.h"

// Окно «О программе» (пункт меню «Справка -> О программе», MAIN.dll).
// Только свойства для отображения, к БД не обращается.
class AboutBackend : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString appName READ appName CONSTANT)
    Q_PROPERTY(QString version READ version CONSTANT)
    Q_PROPERTY(QString description READ description CONSTANT)
    Q_PROPERTY(QString author READ author CONSTANT)
    Q_PROPERTY(QString buildDate READ buildDate CONSTANT)
    Q_PROPERTY(QString qtVersion READ qtVersion CONSTANT)
    Q_PROPERTY(QString technologies READ technologies CONSTANT)
public:
    explicit AboutBackend(Context ctx) : m_ctx(ctx) {}

    QString appName() const { return QStringLiteral("АИС ГАИ"); }
    QString version() const { return QStringLiteral("0.1"); }
    QString description() const {
        return QStringLiteral("Автоматизированная информационная система ГАИ: учёт транспортных "
                              "средств и владельцев, ДТП, техосмотров, угонов.");
    }
    QString author() const { return QStringLiteral("Курсовая работа по дисциплине «Базы данных»"); }
    QString buildDate() const { return QStringLiteral(__DATE__); }
    QString qtVersion() const { return QString::fromLatin1(qVersion()); }
    QString technologies() const {
        return QStringLiteral("C++17, Qt Quick, PostgreSQL, Argon2id");
    }

private:
    Context m_ctx;
};

#endif // ABOUTBACKEND_H