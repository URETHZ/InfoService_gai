#ifndef OWNERSCOMMON_H
#define OWNERSCOMMON_H

#include <QDate>
#include <QDateTime>
#include <QString>
#include <QStringList>
#include <QVariant>
#include <QVariantMap>

// Общие помощники для построения SQL в модуле Owners (юридические и физические лица)
namespace OwnersSql {

inline QVariant nullInt()  { return QVariant(QMetaType(QMetaType::Int)); }
inline QVariant nullText() { return QVariant(QMetaType(QMetaType::QString)); }

inline bool hasValue(const QVariant &v)
{
    return v.isValid() && !v.isNull() && !v.toString().trimmed().isEmpty();
}

// Выражение для внешнего ключа справочника (Город/Улица) и его параметры.
// Приоритет: id_* -> название -> NULL. Возвращает false, если ключи в values не указаны вовсе
// (тогда столбец не трогаем)
inline bool fkExpr(const QVariantMap &values, const char *idKey, const char *nameKey,
                   const char *dictTable, const QString &idParam, const QString &nameParam,
                   QString &expr, QVariantMap &params)
{
    const QString idK = QString::fromUtf8(idKey);
    const QString nameK = QString::fromUtf8(nameKey);
    if (!values.contains(idK) && !values.contains(nameK))
        return false;

    if (hasValue(values.value(idK))) {
        expr = QStringLiteral("CAST(%1 AS integer)").arg(idParam);
        params.insert(idParam, values.value(idK).toInt());
    } else if (hasValue(values.value(nameK))) {
        expr = QStringLiteral("(SELECT d.id FROM maindatabase.\"%1\" d "
                              "WHERE lower(btrim(d.\"Название\")) = lower(btrim(%2)))")
                   .arg(QString::fromUtf8(dictTable), nameParam);
        params.insert(nameParam, values.value(nameK).toString().trimmed());
    } else {
        expr = QStringLiteral("CAST(%1 AS integer)").arg(idParam);
        params.insert(idParam, nullInt());
    }
    return true;
}

// Дата из QML: Date, строка ISO (2016-07-01) или ДД.ММ.ГГГГ -> ISO-строка для CAST(... AS date)
inline bool parseDate(const QVariant &v, QString &iso)
{
    QDate d;
    const int type = v.metaType().id();
    if (type == QMetaType::QDate) {
        d = v.toDate();
    } else if (type == QMetaType::QDateTime) {
        d = v.toDateTime().date();
    } else {
        const QString s = v.toString().trimmed();
        d = QDate::fromString(s, Qt::ISODate);
        if (!d.isValid())
            d = QDate::fromString(s, QStringLiteral("dd.MM.yyyy"));
        if (!d.isValid())
            d = QDateTime::fromString(s, Qt::ISODate).date();
    }
    if (!d.isValid())
        return false;
    iso = d.toString(Qt::ISODate);
    return true;
}

// Параметры запроса с уникальными именами (:p0, :p1, ...): одно имя не используется дважды
struct SqlParams {
    QVariantMap map;
    int counter = 0;

    QString add(const QVariant &value) {
        const QString name = QStringLiteral(":p%1").arg(counter++);
        map.insert(name, value);
        return name;
    }

    // "(:p3, :p4, ...)" для IN (...)
    QString inList(const QStringList &items) {
        QStringList names;
        for (const QString &item : items)
            names << add(item);
        return QStringLiteral("(") + names.join(QStringLiteral(", ")) + QStringLiteral(")");
    }
};

} // namespace OwnersSql

#endif // OWNERSCOMMON_H
