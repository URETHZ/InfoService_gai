#include "theftsBackend.h"
#include "ownersCommon.h"
#include "inputCheck.h"
#include "moduleAPI.h"

using namespace OwnersSql;

TheftsBackend::TheftsBackend(Context ctx)
    : ICrudBackend(ctx),
    m_model(std::make_unique<TableModel>()),
    m_cars(std::make_unique<TableModel>()),
    m_carsSearch(std::make_unique<TableModel>())
{
    m_model->setColumnOrder({ QStringLiteral("Гос. номер"), QStringLiteral("Марка"),
                             QStringLiteral("Модель"), QStringLiteral("Цвет"),
                             QStringLiteral("Дата угона"), QStringLiteral("Статус"),
                             QStringLiteral("id") });
    m_model->setHiddenColumns({ QStringLiteral("id") });
    m_cars->setColumnOrder({ QStringLiteral("Гос. номер"), QStringLiteral("Автомобиль") });
    m_carsSearch->setColumnOrder({ QStringLiteral("Гос. номер"),
                                  QStringLiteral("Автомобиль"),
                                  QStringLiteral("Цвет") });
}

QString TheftsBackend::theftsSelectSql() const
{
    return QString::fromUtf8(R"sql(
SELECT u.id                                   AS "id",
       u."id_Автомобиля"                      AS "Гос. номер",
       to_char(u."Дата_угона", 'DD.MM.YYYY')  AS "Дата угона",
       CASE WHEN u."Метка_розыска"
            THEN 'В розыске' ELSE 'Не в розыске' END AS "Статус",
       COALESCE(br."Название", '')            AS "Марка",
       COALESCE(mo."Название", '')            AS "Модель",
       COALESCE(a."Цвет", '')                 AS "Цвет"
FROM maindatabase."Угон" u
LEFT JOIN maindatabase."Автомобиль" a ON a."Гос_номер" = u."id_Автомобиля"
LEFT JOIN maindatabase."Модель" mo   ON mo.id = a."id_Модели"
LEFT JOIN maindatabase."Марка" br    ON br.id = mo."id_Марки"
)sql");
}

void TheftsBackend::loadData(const QString &userSql)
{
    if (!canSelect()) {
        setError(tr("Недостаточно прав для чтения"));
        return;
    }
    QString text = userSql.trimmed();
    QVariantMap params;
    if (text.isEmpty())
        text = theftsSelectSql() + QStringLiteral(" ORDER BY u.\"Дата_угона\" DESC, u.id");
    const QByteArray utf8 = text.toUtf8();
    const int id = getContext().executeQuery(this, utf8.constData(), &params,
                                             &ICrudBackend::selectCallback, MAINSCHEMA);
    if (id == -1)
        setError(tr("Не удалось отправить запрос"));
}

void TheftsBackend::loadActive()
{
    loadData(theftsSelectSql() + QStringLiteral(" WHERE u.\"Метка_розыска\" = TRUE")
             + QStringLiteral(" ORDER BY u.\"Дата_угона\" DESC, u.id"));
}

void TheftsBackend::loadAll()
{
    loadData();
}

bool TheftsBackend::run(const QString &sql, const QVariantMap &params)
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

bool TheftsBackend::addRow(const QVariantMap &values)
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
    QString dateIso, dateError;
    if (!parseDate(values.value(QStringLiteral("Дата угона")), dateIso)) {
        setError(tr("Неверная дата угона (нужно ДД.ММ.ГГГГ)"));
        return false;
    }
    if (!InputCheck::pastDate(QStringLiteral("Дата угона"), dateIso, dateError)) {   // chk_угон_дата
        setError(dateError);
        return false;
    }
    const bool wanted = values.value(QStringLiteral("Статус")).toString().trimmed()
                        == QStringLiteral("В розыске");

    SqlParams p;
    const QString sql = QStringLiteral(
                            "INSERT INTO maindatabase.\"Угон\" (\"id_Автомобиля\", \"Дата_угона\", \"Метка_розыска\") "
                            "VALUES (%1, CAST(%2 AS date), %3)").arg(p.add(plate), p.add(dateIso), p.add(wanted));
    return run(sql, p.map);
}

bool TheftsBackend::editRow(int id, const QVariantMap &values)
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

    if (values.contains(QStringLiteral("Дата угона"))) {
        QString iso, dateError;
        if (!parseDate(values.value(QStringLiteral("Дата угона")), iso)) {
            setError(tr("Неверная дата угона (нужно ДД.ММ.ГГГГ)"));
            return false;
        }
        if (!InputCheck::pastDate(QStringLiteral("Дата угона"), iso, dateError)) {
            setError(dateError);
            return false;
        }
        sets << QStringLiteral("\"Дата_угона\" = CAST(") + p.add(iso) + QStringLiteral(" AS date)");
    }
    if (values.contains(QStringLiteral("Статус"))) {
        const bool wanted = values.value(QStringLiteral("Статус")).toString().trimmed()
            == QStringLiteral("В розыске");
        sets << QStringLiteral("\"Метка_розыска\" = ") + p.add(wanted);
    }

    if (sets.isEmpty()) {
        setError(tr("Нет изменений для сохранения"));
        return false;
    }
    const QString idParam = p.add(id);
    const QString sql = QStringLiteral("UPDATE maindatabase.\"Угон\" SET %1 WHERE id = %2")
                            .arg(sets.join(QStringLiteral(", ")), idParam);
    return run(sql, p.map);
}

bool TheftsBackend::removeRow(int id)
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
    const QString sql = QStringLiteral("DELETE FROM maindatabase.\"Угон\" WHERE id = %1").arg(p.add(id));
    return run(sql, p.map);
}

void TheftsBackend::loadCars()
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
                                             &TheftsBackend::loadCarsCallback, MAINSCHEMA);
    if (id == -1)
        setError(tr("Не удалось отправить запрос"));
}

void TheftsBackend::loadCarsCallback(void *user, int, const QVariantList &rows, const char *error)
{
    TheftsBackend *self = static_cast<TheftsBackend *>(user);
    if (error) {
        self->setError(QString::fromUtf8(error));
        return;
    }
    self->m_cars->setData(rows);
    emit self->carsLoaded();
}
void TheftsBackend::searchCars(const QString &text)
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
                                             &TheftsBackend::carsSearchCallback, MAINSCHEMA);
    if (id == -1)
        setError(tr("Не удалось отправить запрос"));
}

void TheftsBackend::carsSearchCallback(void *user, int, const QVariantList &rows, const char *error)
{
    TheftsBackend *self = static_cast<TheftsBackend *>(user);
    if (error) {
        self->setError(QString::fromUtf8(error));
        return;
    }
    self->m_carsSearch->setData(rows);
    emit self->carsSearchLoaded();
}
// Фабрика для меню: systemval.menu.func_name = 'Thefts'
MODULE_EXPORT void *Thefts(Context ctx)
{
    return static_cast<void *>(new TheftsBackend(ctx));
}