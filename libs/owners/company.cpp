#include <QVariant>
#include "companyBackend.h"

MODULE_EXPORT int moduleApiVersion()
{
    return MODULE_API_VERSION;
}

namespace {

// Редактируемый атрибут юридического лица: ключ в values == имя столбца в БД
struct Field {
    const char *name;
    bool required;   // NOT NULL в БД: пустое значение не принимается
};

const Field kFields[] = {
    { "Название_организации",   true  },
    { "Аббревиатура",           true  },
    { "Код_ОК_028_2012",        true  },
    { "Телефон",                false },
    { "Номер_дома",             true  },
    { "Фамилия_руководителя",   true  },
    { "Имя_руководителя",       true  },
    { "Отчество_руководителя",  false },
};

const char *kCompanyTable = R"(maindatabase."Юридическое_лицо")";
const char *kOwnerTable   = R"(maindatabase."Владелец")";

QVariant nullInt()  { return QVariant(QMetaType(QMetaType::Int)); }
QVariant nullText() { return QVariant(QMetaType(QMetaType::QString)); }

bool hasValue(const QVariant &v)
{
    return v.isValid() && !v.isNull() && !v.toString().trimmed().isEmpty();
}

// Выражение для внешнего ключа справочника (Город/Улица) и его параметры.
// Приоритет: id_* -> название -> NULL. Возвращает false, если ключ в values не указан вовсе
bool fkExpr(const QVariantMap &values, const char *idKey, const char *nameKey,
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

QVariant fieldValue(const Field &f, const QVariantMap &values)
{
    const QVariant v = values.value(QString::fromUtf8(f.name));
    if (!hasValue(v))
        return nullText();
    return v.toString().trimmed();
}

} // namespace

CompanyBackend::CompanyBackend(Context ctx)
    : IOwnerBackend(ctx), m_model(std::make_unique<TableModel>())
{
    m_model->setColumnOrder({
        QStringLiteral("id"),
        QStringLiteral("Название_организации"),
        QStringLiteral("Аббревиатура"),
        QStringLiteral("Код_ОК_028_2012"),
        QStringLiteral("Телефон"),
        QStringLiteral("Город"),
        QStringLiteral("Улица"),
        QStringLiteral("Номер_дома"),
        QStringLiteral("Фамилия_руководителя"),
        QStringLiteral("Имя_руководителя"),
        QStringLiteral("Отчество_руководителя")
    });
    // внешние ключи хранятся в модели, но в таблице не видны
    m_model->setHiddenColumns({
        QStringLiteral("id_Города"),
        QStringLiteral("id_Улицы"),
        QStringLiteral("id_Владельца")
    });
}

void CompanyBackend::loadData(const QString &userSql)
{
    if (!canSelect()) {
        setError(QStringLiteral("Недостаточно прав для чтения"));
        return;
    }
    const QString sql = userSql.trimmed().isEmpty() ? QString::fromUtf8(R"sql(
SELECT c.id,
       c."Название_организации",
       c."Аббревиатура",
       c."Код_ОК_028_2012",
       c."Телефон",
       ct."Название" AS "Город",
       st."Название" AS "Улица",
       c."Номер_дома",
       c."Фамилия_руководителя",
       c."Имя_руководителя",
       c."Отчество_руководителя",
       c."id_Города",
       c."id_Улицы",
       c."id_Владельца"
FROM maindatabase."Юридическое_лицо" c
LEFT JOIN maindatabase."Город" ct ON ct.id = c."id_Города"
LEFT JOIN maindatabase."Улица" st ON st.id = c."id_Улицы"
ORDER BY c.id
)sql") : userSql;

    QVariantMap params;
    const QByteArray utf8 = sql.toUtf8();
    const int id = getContext().executeQuery(this, utf8.constData(), &params,
                                             &ICrudBackend::selectCallback, MAINSCHEMA);
    if (id == -1)
        setError(QStringLiteral("Не удалось отправить запрос"));
}

// Отправка INSERT/UPDATE/DELETE; после успеха modifyCallback перезагружает таблицу
bool CompanyBackend::run(const QString &sql, const QVariantMap &params)
{
    const QByteArray utf8 = sql.toUtf8();
    const int id = getContext().executeQuery(this, utf8.constData(), &params,
                                             &ICrudBackend::modifyCallback, MAINSCHEMA);
    if (id == -1) {
        setError(QStringLiteral("Не удалось отправить запрос"));
        return false;
    }
    return true;
}

bool CompanyBackend::addRow(const QVariantMap &values)
{
    if (!canAdd()) {
        setError(QStringLiteral("Недостаточно прав для добавления"));
        return false;
    }

    QStringList columns, exprs;
    QVariantMap params;

    int n = 0;
    for (const Field &f : kFields) {
        if (f.required && !hasValue(values.value(QString::fromUtf8(f.name)))) {
            setError(QStringLiteral("Не заполнено поле: ") + QString::fromUtf8(f.name));
            return false;
        }
        const QString p = QStringLiteral(":v%1").arg(n++);
        columns << QStringLiteral("\"%1\"").arg(QString::fromUtf8(f.name));
        exprs << p;
        params.insert(p, fieldValue(f, values));
    }

    QString expr;
    if (fkExpr(values, "id_Города", "Город", "Город", ":city", ":cityName", expr, params)) {
        columns << QStringLiteral("\"id_Города\"");
        exprs << expr;
    }
    if (fkExpr(values, "id_Улицы", "Улица", "Улица", ":street", ":streetName", expr, params)) {
        columns << QStringLiteral("\"id_Улицы\"");
        exprs << expr;
    }

    // Владелец и юридическое лицо создаются одним запросом: либо оба, либо ни одного
    const QString sql = QStringLiteral(
        "WITH o AS (INSERT INTO %1 DEFAULT VALUES RETURNING id) "
        "INSERT INTO %2 (\"id_Владельца\", %3) SELECT o.id, %4 FROM o")
        .arg(QString::fromUtf8(kOwnerTable), QString::fromUtf8(kCompanyTable),
             columns.join(QStringLiteral(", ")), exprs.join(QStringLiteral(", ")));
    return run(sql, params);
}

bool CompanyBackend::editRow(int row, const QVariantMap &values)
{
    if (!canEdit()) {
        setError(QStringLiteral("Недостаточно прав для изменения"));
        return false;
    }

    QStringList sets;
    QVariantMap params;

    int n = 0;
    for (const Field &f : kFields) {
        const QString key = QString::fromUtf8(f.name);
        if (!values.contains(key))
            continue;               // меняем только переданные поля
        if (f.required && !hasValue(values.value(key))) {
            setError(QStringLiteral("Не заполнено поле: ") + key);
            return false;
        }
        const QString p = QStringLiteral(":v%1").arg(n++);
        sets << QStringLiteral("\"%1\" = %2").arg(key, p);
        params.insert(p, fieldValue(f, values));
    }

    QString expr;
    if (fkExpr(values, "id_Города", "Город", "Город", ":city", ":cityName", expr, params))
        sets << QStringLiteral("\"id_Города\" = ") + expr;
    if (fkExpr(values, "id_Улицы", "Улица", "Улица", ":street", ":streetName", expr, params))
        sets << QStringLiteral("\"id_Улицы\" = ") + expr;

    if (sets.isEmpty()) {
        setError(QStringLiteral("Нет изменений для сохранения"));
        return false;
    }

    params.insert(QStringLiteral(":id"), row);
    const QString sql = QStringLiteral("UPDATE %1 SET %2 WHERE id = :id")
                            .arg(QString::fromUtf8(kCompanyTable), sets.join(QStringLiteral(", ")));
    return run(sql, params);
}

bool CompanyBackend::removeRow(int row)
{
    if (!canDelete()) {
        setError(QStringLiteral("Недостаточно прав для удаления"));
        return false;
    }

    // Вместе с юридическим лицом удаляется и его запись-супертип Владелец.
    // Если на владельца ссылаются автомобили, БД отклонит весь запрос целиком
    QVariantMap params;
    params.insert(QStringLiteral(":id"), row);
    const QString sql = QStringLiteral(
        "WITH d AS (DELETE FROM %1 WHERE id = :id RETURNING \"id_Владельца\") "
        "DELETE FROM %2 WHERE id IN (SELECT \"id_Владельца\" FROM d)")
        .arg(QString::fromUtf8(kCompanyTable), QString::fromUtf8(kOwnerTable));
    return run(sql, params);
}

// Фабрика для меню: systemval.menu.func_name = 'Company'
MODULE_EXPORT void *Company(Context ctx)
{
    return static_cast<void *>(new CompanyBackend(ctx));
}
