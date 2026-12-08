#include "inspectionsBackend.h"
#include "ownersCommon.h"
#include "moduleAPI.h"

using namespace OwnersSql;

namespace {
double toDouble(const QVariant &v)
{
    QString s = v.toString().trimmed();
    s.replace(QLatin1Char(','), QLatin1Char('.'));
    return s.toDouble();
}
} // namespace

InspectionsBackend::InspectionsBackend(Context ctx)
    : ICrudBackend(ctx),
    m_model(std::make_unique<TableModel>()),
    m_cars(std::make_unique<TableModel>()),
    m_inspectors(std::make_unique<TableModel>()),
    m_carsSearch(std::make_unique<TableModel>())
{
    m_model->setColumnOrder({ QStringLiteral("Гос. номер"), QStringLiteral("Марка"),
                             QStringLiteral("Модель"), QStringLiteral("Дата ТО"),
                             QStringLiteral("Следующий ТО"), QStringLiteral("Статус"),
                             QStringLiteral("Пробег"), QStringLiteral("Оплата ТО"),
                             QStringLiteral("Оплата знака"), QStringLiteral("Номер талона"),
                             QStringLiteral("Инспектор"), QStringLiteral("id"),
                             QStringLiteral("id_Инспектора") });
    m_model->setHiddenColumns({ QStringLiteral("id"), QStringLiteral("id_Инспектора") });
    m_cars->setColumnOrder({ QStringLiteral("Гос. номер"), QStringLiteral("Автомобиль") });
    m_inspectors->setColumnOrder({ QStringLiteral("id"), QStringLiteral("Инспектор") });
    m_carsSearch->setColumnOrder({ QStringLiteral("Гос. номер"),
                                  QStringLiteral("Автомобиль"),
                                  QStringLiteral("Цвет") });
}

QString InspectionsBackend::inspectionsSelectSql() const
{
    return QString::fromUtf8(R"sql(
SELECT t.id                                  AS "id",
       t."id_Автомобиля"                     AS "Гос. номер",
       to_char(t."Дата_ТО", 'DD.MM.YYYY')    AS "Дата ТО",
       to_char(t."Дата_ТО" + INTERVAL '1 year', 'DD.MM.YYYY') AS "Следующий ТО",
       CASE WHEN t."Дата_ТО" + INTERVAL '1 year' < CURRENT_DATE
            THEN 'Просрочен' ELSE 'Действителен' END          AS "Статус",
       t."Пробег"                            AS "Пробег",
       t."Оплата_ТО"                         AS "Оплата ТО",
       t."Оплата_знака"                      AS "Оплата знака",
       t."Номер_талона"                      AS "Номер талона",
       COALESCE(btrim(concat_ws(' ', i."Фамилия", i."Имя", i."Отчество")), '') AS "Инспектор",
       t."id_Инспектора"                     AS "id_Инспектора",
       COALESCE(br."Название", '')           AS "Марка",
       COALESCE(mo."Название", '')           AS "Модель"
FROM maindatabase."ТехОсмотр" t
LEFT JOIN maindatabase."Инспектор" i  ON i.id = t."id_Инспектора"
LEFT JOIN maindatabase."Автомобиль" a ON a."Гос_номер" = t."id_Автомобиля"
LEFT JOIN maindatabase."Модель" mo   ON mo.id = a."id_Модели"
LEFT JOIN maindatabase."Марка" br    ON br.id = mo."id_Марки"
)sql");
}

void InspectionsBackend::loadData(const QString &userSql)
{
    if (!canSelect()) {
        setError(tr("Недостаточно прав для чтения"));
        return;
    }
    QString text = userSql.trimmed();
    QVariantMap params;
    if (text.isEmpty())
        text = inspectionsSelectSql() + QStringLiteral(" ORDER BY t.\"Дата_ТО\" DESC, t.id");
    const QByteArray utf8 = text.toUtf8();
    const int id = getContext().executeQuery(this, utf8.constData(), &params,
                                             &ICrudBackend::selectCallback, MAINSCHEMA);
    if (id == -1)
        setError(tr("Не удалось отправить запрос"));
}

void InspectionsBackend::loadOverdue()
{
    loadData(inspectionsSelectSql()
             + QStringLiteral(" WHERE t.\"Дата_ТО\" + INTERVAL '1 year' < CURRENT_DATE")
             + QStringLiteral(" ORDER BY t.\"Дата_ТО\""));
}

void InspectionsBackend::loadAll()
{
    loadData();
}

bool InspectionsBackend::run(const QString &sql, const QVariantMap &params)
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

bool InspectionsBackend::addRow(const QVariantMap &values)
{
    if (!canAdd()) {
        setError(tr("Недостаточно прав для добавления"));
        return false;
    }
    const QString plate = values.value(QStringLiteral("Гос. номер")).toString().trimmed().toUpper();
    if (plate.isEmpty()) {
        setError(tr("Не выбран автомобиль"));
        return false;
    }
    QString dateIso;
    if (!parseDate(values.value(QStringLiteral("Дата ТО")), dateIso)) {
        setError(tr("Неверная дата ТО (нужно ДД.ММ.ГГГГ)"));
        return false;
    }
    const double probeg = toDouble(values.value(QStringLiteral("Пробег")));
    const double oplata = toDouble(values.value(QStringLiteral("Оплата ТО")));
    const double oplataZnaka = toDouble(values.value(QStringLiteral("Оплата знака")));
    const QString nomer = values.value(QStringLiteral("Номер талона")).toString().trimmed();
    if (nomer.isEmpty()) {
        setError(tr("Не заполнено поле: Номер талона"));
        return false;
    }
    const int inspector = values.value(QStringLiteral("Инспектор")).toInt();

    SqlParams p;
    QStringList cols = { QStringLiteral("\"id_Автомобиля\""), QStringLiteral("\"Дата_ТО\""),
                        QStringLiteral("\"Пробег\""), QStringLiteral("\"Оплата_ТО\""),
                        QStringLiteral("\"Оплата_знака\""), QStringLiteral("\"Номер_талона\"") };
    QStringList vals = { p.add(plate),
                        QStringLiteral("CAST(%1 AS date)").arg(p.add(dateIso)),
                        p.add(probeg), p.add(oplata), p.add(oplataZnaka), p.add(nomer) };
    if (inspector > 0) {
        cols << QStringLiteral("\"id_Инспектора\"");
        vals << p.add(inspector);
    }
    const QString sql = QStringLiteral("INSERT INTO maindatabase.\"ТехОсмотр\" (%1) VALUES (%2)")
                            .arg(cols.join(QStringLiteral(", ")), vals.join(QStringLiteral(", ")));
    return run(sql, p.map);
}

bool InspectionsBackend::editRow(int id, const QVariantMap &values)
{
    if (!canEdit()) {
        setError(tr("Недостаточно прав для изменения"));
        return false;
    }
    if (id <= 0) {
        setError(tr("Не указан идентификатор записи"));
        return false;
    }
    QStringList sets;
    SqlParams p;

    if (values.contains(QStringLiteral("Дата ТО"))) {
        QString iso;
        if (!parseDate(values.value(QStringLiteral("Дата ТО")), iso)) {
            setError(tr("Неверная дата ТО (нужно ДД.ММ.ГГГГ)"));
            return false;
        }
        sets << QStringLiteral("\"Дата_ТО\" = CAST(") + p.add(iso) + QStringLiteral(" AS date)");
    }
    if (values.contains(QStringLiteral("Пробег")))
        sets << QStringLiteral("\"Пробег\" = ") + p.add(toDouble(values.value(QStringLiteral("Пробег"))));
    if (values.contains(QStringLiteral("Оплата ТО")))
        sets << QStringLiteral("\"Оплата_ТО\" = ") + p.add(toDouble(values.value(QStringLiteral("Оплата ТО"))));
    if (values.contains(QStringLiteral("Оплата знака")))
        sets << QStringLiteral("\"Оплата_знака\" = ") + p.add(toDouble(values.value(QStringLiteral("Оплата знака"))));
    if (values.contains(QStringLiteral("Номер талона"))) {
        const QString nomer = values.value(QStringLiteral("Номер талона")).toString().trimmed();
        if (nomer.isEmpty()) {
            setError(tr("Не заполнено поле: Номер талона"));
            return false;
        }
        sets << QStringLiteral("\"Номер_талона\" = ") + p.add(nomer);
    }
    if (values.contains(QStringLiteral("Инспектор"))) {
        const int inspector = values.value(QStringLiteral("Инспектор")).toInt();
        sets << QStringLiteral("\"id_Инспектора\" = ")
                    + (inspector > 0 ? p.add(inspector) : p.add(nullText()));
    }

    if (sets.isEmpty()) {
        setError(tr("Нет изменений для сохранения"));
        return false;
    }
    const QString idParam = p.add(id);
    const QString sql = QStringLiteral("UPDATE maindatabase.\"ТехОсмотр\" SET %1 WHERE id = %2")
                            .arg(sets.join(QStringLiteral(", ")), idParam);
    return run(sql, p.map);
}

bool InspectionsBackend::removeRow(int id)
{
    if (!canDelete()) {
        setError(tr("Недостаточно прав для удаления"));
        return false;
    }
    if (id <= 0) {
        setError(tr("Не указан идентификатор записи"));
        return false;
    }
    SqlParams p;
    const QString sql = QStringLiteral("DELETE FROM maindatabase.\"ТехОсмотр\" WHERE id = %1").arg(p.add(id));
    return run(sql, p.map);
}

void InspectionsBackend::loadCars()
{
    if (!canSelect()) {
        setError(tr("Недостаточно прав для чтения"));
        return;
    }
    QVariantMap params;
    const QByteArray sql = QByteArrayLiteral(
        "SELECT a.\"Гос_номер\" AS \"Гос. номер\", "
        "a.\"Гос_номер\" || ' · ' || COALESCE(br.\"Название\", '') || ' ' || COALESCE(mo.\"Название\", '') AS \"Автомобиль\" "
        "FROM maindatabase.\"Автомобиль\" a "
        "LEFT JOIN maindatabase.\"Модель\" mo ON mo.id = a.\"id_Модели\" "
        "LEFT JOIN maindatabase.\"Марка\" br ON br.id = mo.\"id_Марки\" "
        "ORDER BY a.\"Гос_номер\"");
    const int id = getContext().executeQuery(this, sql.constData(), &params,
                                             &InspectionsBackend::loadCarsCallback, MAINSCHEMA);
    if (id == -1)
        setError(tr("Не удалось отправить запрос"));
}

void InspectionsBackend::loadCarsCallback(void *user, int, const QVariantList &rows, const char *error)
{
    InspectionsBackend *self = static_cast<InspectionsBackend *>(user);
    if (error) {
        self->setError(QString::fromUtf8(error));
        return;
    }
    self->m_cars->setData(rows);
    emit self->carsLoaded();
}

void InspectionsBackend::loadInspectors()
{
    if (!canSelect()) {
        setError(tr("Недостаточно прав для чтения"));
        return;
    }
    QVariantMap params;
    const QByteArray sql = QByteArrayLiteral(
        "SELECT id, btrim(concat_ws(' ', \"Фамилия\", \"Имя\", \"Отчество\")) AS \"Инспектор\" "
        "FROM maindatabase.\"Инспектор\" ORDER BY \"Фамилия\", \"Имя\"");
    const int id = getContext().executeQuery(this, sql.constData(), &params,
                                             &InspectionsBackend::loadInspectorsCallback, MAINSCHEMA);
    if (id == -1)
        setError(tr("Не удалось отправить запрос"));
}

void InspectionsBackend::loadInspectorsCallback(void *user, int, const QVariantList &rows, const char *error)
{
    InspectionsBackend *self = static_cast<InspectionsBackend *>(user);
    if (error) {
        self->setError(QString::fromUtf8(error));
        return;
    }
    self->m_inspectors->setData(rows);
    emit self->inspectorsLoaded();
}
void InspectionsBackend::searchCars(const QString &text)
{
    if (!canSelect()) {
        setError(tr("Недостаточно прав для чтения"));
        return;
    }
    const QString needle = text.trimmed();
    QVariantMap params;
    QString sql = QString::fromUtf8(R"sql(
SELECT a."Гос_номер" AS "Гос. номер",
       COALESCE(br."Название", '') || ' ' || COALESCE(mo."Название", '') AS "Автомобиль",
       COALESCE(a."Цвет", '') AS "Цвет"
FROM maindatabase."Автомобиль" a
LEFT JOIN maindatabase."Модель" mo ON mo.id = a."id_Модели"
LEFT JOIN maindatabase."Марка" br  ON br.id = mo."id_Марки"
)sql");
    if (!needle.isEmpty()) {
        sql += QStringLiteral(" WHERE a.\"Гос_номер\" ILIKE :q"
                              " OR COALESCE(br.\"Название\", '') ILIKE :q"
                              " OR COALESCE(mo.\"Название\", '') ILIKE :q");
        params.insert(QStringLiteral(":q"), QStringLiteral("%%1%").arg(needle));
    }
    sql += QStringLiteral(" ORDER BY a.\"Гос_номер\" LIMIT 50");

    const QByteArray utf8 = sql.toUtf8();
    const int id = getContext().executeQuery(this, utf8.constData(), &params,
                                             &InspectionsBackend::carsSearchCallback, MAINSCHEMA);
    if (id == -1)
        setError(tr("Не удалось отправить запрос"));
}

void InspectionsBackend::carsSearchCallback(void *user, int, const QVariantList &rows, const char *error)
{
    InspectionsBackend *self = static_cast<InspectionsBackend *>(user);
    if (error) {
        self->setError(QString::fromUtf8(error));
        return;
    }
    self->m_carsSearch->setData(rows);
    emit self->carsSearchLoaded();
}
// Фабрика для меню: systemval.menu.func_name = 'Inspections'
MODULE_EXPORT void *Inspections(Context ctx)
{
    return static_cast<void *>(new InspectionsBackend(ctx));
}