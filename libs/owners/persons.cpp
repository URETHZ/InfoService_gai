#include <QVariant>
#include <QCoreApplication>
#include "personBackend.h"
#include "ownersCommon.h"
#include "inputCheck.h"

// moduleApiVersion для всей Owners.dll экспортируется в company.cpp

using namespace OwnersSql;

namespace {

// Редактируемый атрибут физического лица: ключ в values == имя столбца в БД
struct Field {
    const char *name;
    bool required;   // NOT NULL в БД: пустое значение не принимается
    bool isDate;
};

const Field kFields[] = {
    { "Фамилия",        true,  false },
    { "Имя",            true,  false },
    { "Отчество",       false, false },
    { "Серия_паспорта", true,  false },
    { "Номер_паспорта", true,  false },
    { "Кем_выдан",      true,  false },
    { "Дата_выдачи",    true,  true  },   // дата выдачи паспорта
    { "Телефон",        false, false },
    { "Номер_дома",     true,  false },
};

const char *kPersonTable = R"(maindatabase."Физическое_лицо")";
const char *kOwnerTable  = R"(maindatabase."Владелец")";
const char *kLinkTable   = R"(maindatabase."ВладельцыАвто")";

// Выражение значения поля и его параметр. false + текст ошибки, если значение недопустимо
bool fieldExpr(const Field &f, const QVariantMap &values, SqlParams &params,
               QString &expr, QString &error)
{
    const QString name = QString::fromUtf8(f.name);
    const QVariant v = values.value(name);

    if (!hasValue(v)) {
        if (f.required) {
            error = QCoreApplication::translate("PersonBackend", "Не заполнено поле: %1").arg(name);
            return false;
        }
        expr = params.add(nullText());
        return true;
    }
    if (f.isDate) {
        QString iso;
        if (!parseDate(v, iso)) {
            error = QCoreApplication::translate("PersonBackend", "Неверная дата в поле: %1").arg(name);
            return false;
        }
        if (!InputCheck::pastDate(name, iso, error))   // не раньше 1900 и не в будущем (chk_физ_дата_выдачи)
            return false;
        expr = QStringLiteral("CAST(%1 AS date)").arg(params.add(iso));
        return true;
    }
    QString text = v.toString();
    if (!InputCheck::column(name, text, error))   // формат и длина по правилам столбца
        return false;
    expr = params.add(text);
    return true;
}

} // namespace

PersonBackend::PersonBackend(Context ctx)
    : IOwnerBackend(ctx),
      m_model(std::make_unique<TableModel>()),
      m_licenses(std::make_unique<TableModel>()),
      m_categories(std::make_unique<TableModel>())
{
    m_model->setColumnOrder({
        QStringLiteral("id"),
        QStringLiteral("Фамилия"),
        QStringLiteral("Имя"),
        QStringLiteral("Отчество"),
        QStringLiteral("Серия_паспорта"),
        QStringLiteral("Номер_паспорта"),
        QStringLiteral("Кем_выдан"),
        QStringLiteral("Дата_выдачи"),
        QStringLiteral("Телефон"),
        QStringLiteral("Город"),
        QStringLiteral("Улица"),
        QStringLiteral("Номер_дома")
    });
    // внешние ключи хранятся в модели, но в таблице не видны
    m_model->setHiddenColumns({
        QStringLiteral("id_Города"),
        QStringLiteral("id_Улицы"),
        QStringLiteral("id_Владельца")
    });

    m_licenses->setColumnOrder({
        QStringLiteral("id"),
        QStringLiteral("Номер_ВУ"),
        QStringLiteral("Дата_выдачи"),
        QStringLiteral("Категории")
    });
    m_categories->setColumnOrder({ QStringLiteral("id"), QStringLiteral("Название") });
}

void PersonBackend::loadData(const QString &userSql)
{
    if (!canSelect()) {
        setError(tr("Недостаточно прав для чтения"));
        return;
    }
    if (!m_categoriesLoaded)
        loadCategories();   // справочник категорий нужен карточке ВУ

    const QString sql = userSql.trimmed().isEmpty() ? QString::fromUtf8(R"sql(
SELECT p.id,
       p."Фамилия",
       p."Имя",
       p."Отчество",
       p."Серия_паспорта",
       p."Номер_паспорта",
       p."Кем_выдан",
       to_char(p."Дата_выдачи", 'DD.MM.YYYY') AS "Дата_выдачи",
       p."Телефон",
       ct."Название" AS "Город",
       st."Название" AS "Улица",
       p."Номер_дома",
       p."id_Города",
       p."id_Улицы",
       va."id_Владельца"
FROM maindatabase."Физическое_лицо" p
LEFT JOIN maindatabase."ВладельцыАвто" va ON va."id_ФизЛица" = p.id
LEFT JOIN maindatabase."Город" ct ON ct.id = p."id_Города"
LEFT JOIN maindatabase."Улица" st ON st.id = p."id_Улицы"
ORDER BY p.id
)sql") : userSql;

    QVariantMap params;
    const QByteArray utf8 = sql.toUtf8();
    const int id = getContext().executeQuery(this, utf8.constData(), &params,
                                             &ICrudBackend::selectCallback, MAINSCHEMA);
    if (id == -1)
        setError(tr("Не удалось отправить запрос"));
}

// Отправка INSERT/UPDATE/DELETE; после успеха modifyCallback перезагружает таблицу
bool PersonBackend::run(const QString &sql, const QVariantMap &params)
{
    const QByteArray utf8 = sql.toUtf8();
    const int id = getContext().executeQuery(this, utf8.constData(), &params,
                                             &ICrudBackend::modifyCallback, MAINSCHEMA);
    if (id == -1) {
        setError(tr("Не удалось отправить запрос"));
        return false;
    }
    return true;
}

bool PersonBackend::addRow(const QVariantMap &values)
{
    if (!canAdd()) {
        setError(tr("Недостаточно прав для добавления"));
        return false;
    }

    SqlParams params;
    QStringList columns, exprs;
    for (const Field &f : kFields) {
        QString expr, error;
        if (!fieldExpr(f, values, params, expr, error)) {
            setError(error);
            return false;
        }
        columns << QStringLiteral("\"%1\"").arg(QString::fromUtf8(f.name));
        exprs << expr;
    }

    QString expr;
    if (fkExpr(values, "id_Города", "Город", "Город", ":city", ":cityName", expr, params.map)) {
        columns << QStringLiteral("\"id_Города\"");
        exprs << expr;
    }
    if (fkExpr(values, "id_Улицы", "Улица", "Улица", ":street", ":streetName", expr, params.map)) {
        columns << QStringLiteral("\"id_Улицы\"");
        exprs << expr;
    }

    // Владелец, лицо и запись ВладельцыАвто создаются одним запросом: либо все, либо ничего
    const QString sql = QStringLiteral(
        "WITH o AS (INSERT INTO %1 DEFAULT VALUES RETURNING id), "
        "p AS (INSERT INTO %2 (%3) VALUES (%4) RETURNING id) "
        "INSERT INTO %5 (\"id_Владельца\", \"id_ФизЛица\") SELECT o.id, p.id FROM o, p")
        .arg(QString::fromUtf8(kOwnerTable), QString::fromUtf8(kPersonTable),
             columns.join(QStringLiteral(", ")), exprs.join(QStringLiteral(", ")),
             QString::fromUtf8(kLinkTable));
    return run(sql, params.map);
}

bool PersonBackend::editRow(int row, const QVariantMap &values)
{
    if (!canEdit()) {
        setError(tr("Недостаточно прав для изменения"));
        return false;
    }

    SqlParams params;
    QStringList sets;
    for (const Field &f : kFields) {
        if (!values.contains(QString::fromUtf8(f.name)))
            continue;               // меняем только переданные поля
        QString expr, error;
        if (!fieldExpr(f, values, params, expr, error)) {
            setError(error);
            return false;
        }
        sets << QStringLiteral("\"%1\" = %2").arg(QString::fromUtf8(f.name), expr);
    }

    QString expr;
    if (fkExpr(values, "id_Города", "Город", "Город", ":city", ":cityName", expr, params.map))
        sets << QStringLiteral("\"id_Города\" = ") + expr;
    if (fkExpr(values, "id_Улицы", "Улица", "Улица", ":street", ":streetName", expr, params.map))
        sets << QStringLiteral("\"id_Улицы\" = ") + expr;

    if (sets.isEmpty()) {
        setError(tr("Нет изменений для сохранения"));
        return false;
    }

    const QString id = params.add(row);
    const QString sql = QStringLiteral("UPDATE %1 SET %2 WHERE id = %3")
                            .arg(QString::fromUtf8(kPersonTable), sets.join(QStringLiteral(", ")), id);
    return run(sql, params.map);
}

bool PersonBackend::removeRow(int row)
{
    if (!canDelete()) {
        setError(tr("Недостаточно прав для удаления"));
        return false;
    }

    // Удаляются: категории и сами ВУ лица, запись ВладельцыАвто, лицо и его Владелец.
    // Если на владельца записаны автомобили, БД отклонит весь запрос целиком
    SqlParams p;
    const QString own = p.add(row), cats = p.add(row), lic = p.add(row),
                  link = p.add(row), person = p.add(row);
    const QString sql = QStringLiteral(
        "WITH own AS (SELECT \"id_Владельца\" FROM %1 WHERE \"id_ФизЛица\" = %2), "
        "dc AS (DELETE FROM maindatabase.\"Открытые_категории_ВУ\" WHERE \"id_ВУ\" IN "
        "(SELECT id FROM maindatabase.\"ВУ\" WHERE \"id_ФизЛица\" = %3)), "
        "dl AS (DELETE FROM maindatabase.\"ВУ\" WHERE \"id_ФизЛица\" = %4), "
        "dv AS (DELETE FROM %1 WHERE \"id_ФизЛица\" = %5), "
        "dp AS (DELETE FROM %6 WHERE id = %7) "
        "DELETE FROM %8 WHERE id IN (SELECT \"id_Владельца\" FROM own)")
        .arg(QString::fromUtf8(kLinkTable), own, cats, lic, link,
             QString::fromUtf8(kPersonTable), person, QString::fromUtf8(kOwnerTable));
    return run(sql, p.map);
}

// Фабрика для меню: systemval.menu.func_name = 'Person'
MODULE_EXPORT void *Person(Context ctx)
{
    return static_cast<void *>(new PersonBackend(ctx));
}
