#include "accidentsBackend.h"
#include "ownersCommon.h"
#include "inputCheck.h"
#include "moduleAPI.h"

#include <QDateTime>
#include <QRegularExpression>

using namespace OwnersSql;

namespace {

const QString kDateTimeFormat = QStringLiteral("dd.MM.yyyy HH:mm");

// Разбор "ДД.ММ.ГГГГ ЧЧ:ММ". Дата не позже текущего момента (CHECK chk_ДТП_дата)
bool parseAccidentTime(const QVariant &v, QString &iso, QString &error)
{
    const QString s = v.toString().trimmed();
    QDateTime dt = QDateTime::fromString(s, kDateTimeFormat);
    if (!dt.isValid())
        dt = QDateTime::fromString(s, Qt::ISODate);
    if (!dt.isValid()) {
        error = QObject::tr("Неверная дата и время ДТП (нужно ДД.ММ.ГГГГ ЧЧ:ММ)");
        return false;
    }
    if (dt.date().year() < 1900) {
        error = QObject::tr("Год ДТП не может быть раньше 1900");
        return false;
    }
    if (dt > QDateTime::currentDateTime()) {
        error = QObject::tr("Дата и время ДТП не могут быть в будущем");
        return false;
    }
    iso = dt.toString(Qt::ISODate);
    return true;
}

// Целый id из формы или NULL, если поле не выбрано
QVariant idOrNull(const QVariantMap &values, const QString &key)
{
    const QVariant v = values.value(key);
    if (!hasValue(v))
        return nullInt();
    bool ok = false;
    const int id = v.toString().trimmed().toInt(&ok);
    return (ok && id > 0) ? QVariant(id) : nullInt();
}

} // namespace

QStringList AccidentsBackend::accidentTypes() const
{
    // порядок и написание - как в chk_ДТП_тип
    return {
        QStringLiteral("наезд на пешехода"), QStringLiteral("наезд на ограждение"),
        QStringLiteral("наезд на столб"), QStringLiteral("лобовое столкновение"),
        QStringLiteral("боковое столкновение"), QStringLiteral("наезд на стоящий транспорт"),
        QStringLiteral("опрокидывание"), QStringLiteral("иное")
    };
}

QStringList AccidentsBackend::severities() const
{
    // как в chk_ДТП_тяжесть
    return {
        QStringLiteral("легкая"), QStringLiteral("средняя"),
        QStringLiteral("тяжелая"), QStringLiteral("с погибшими")
    };
}

AccidentsBackend::AccidentsBackend(Context ctx)
    : ICrudBackend(ctx),
    m_model(std::make_unique<TableModel>()),
    m_participants(std::make_unique<TableModel>()),
    m_carsSearch(std::make_unique<TableModel>()),
    m_cities(std::make_unique<TableModel>()),
    m_streets(std::make_unique<TableModel>()),
    m_inspectors(std::make_unique<TableModel>())
{
    m_model->setColumnOrder({
        QStringLiteral("Дата и время"), QStringLiteral("Тип ДТП"),
        QStringLiteral("Степень тяжести"), QStringLiteral("Город"),
        QStringLiteral("Улица"), QStringLiteral("Дом"), QStringLiteral("Инспектор"),
        QStringLiteral("Участников"), QStringLiteral("Виновник скрылся"),
        QStringLiteral("Описание"), QStringLiteral("id")
    });
    m_model->setHiddenColumns({ QStringLiteral("id") });

    m_participants->setColumnOrder({
        QStringLiteral("Гос. номер"), QStringLiteral("Марка"), QStringLiteral("Модель"),
        QStringLiteral("Тип ТС"), QStringLiteral("Цвет")
    });
    m_carsSearch->setColumnOrder({
        QStringLiteral("Гос. номер"), QStringLiteral("Автомобиль"), QStringLiteral("Цвет")
    });
    m_cities->setColumnOrder({ QStringLiteral("id"), QStringLiteral("Название") });
    m_streets->setColumnOrder({ QStringLiteral("id"), QStringLiteral("Название") });
    m_inspectors->setColumnOrder({ QStringLiteral("id"), QStringLiteral("Инспектор") });
}

QString AccidentsBackend::accidentsSelectSql()
{
    return QString::fromUtf8(R"sql(
SELECT d.id                                                  AS "id",
       to_char(d."Дата_и_время_ДТП", 'DD.MM.YYYY HH24:MI')  AS "Дата и время",
       d."Тип_ДТП"                                           AS "Тип ДТП",
       d."Степень_тяжести"                                   AS "Степень тяжести",
       COALESCE(c."Название", '')                            AS "Город",
       COALESCE(s."Название", '')                            AS "Улица",
       COALESCE(d."Номер_ближайшего_дома", '')               AS "Дом",
       COALESCE(btrim(concat_ws(' ', i."Фамилия", i."Имя", i."Отчество")), '') AS "Инспектор",
       (SELECT count(*) FROM maindatabase."Участники_ДТП" u
         WHERE u."id_ДТП" = d.id)                            AS "Участников",
       CASE WHEN d."Виновник_скрылся" THEN 'Да' ELSE 'Нет' END AS "Виновник скрылся",
       COALESCE(d."Описание", '')                            AS "Описание"
FROM maindatabase."ДТП" d
LEFT JOIN maindatabase."Город" c      ON c.id = d."id_Города"
LEFT JOIN maindatabase."Улица" s      ON s.id = d."id_Улицы"
LEFT JOIN maindatabase."Инспектор" i  ON i.id = d."id_Инспектора"
)sql");
}

void AccidentsBackend::loadData(const QString &userSql)
{
    if (!canSelect()) {
        setError(tr("Недостаточно прав для чтения"));
        return;
    }
    QString text = userSql.trimmed();
    QVariantMap params;
    if (text.isEmpty())
        text = accidentsSelectSql()
               + QStringLiteral(" ORDER BY d.\"Дата_и_время_ДТП\" DESC, d.id DESC");

    const QByteArray utf8 = text.toUtf8();
    const int id = getContext().executeQuery(this, utf8.constData(), &params,
                                             &ICrudBackend::selectCallback, MAINSCHEMA);
    if (id == -1)
        setError(tr("Не удалось отправить запрос"));
}

bool AccidentsBackend::run(const QString &sql, const QVariantMap &params)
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

bool AccidentsBackend::addRow(const QVariantMap &values)
{
    if (!canAdd()) {
        setError(tr("Недостаточно прав для добавления"));
        return false;
    }

    // --- проверки до отправки в БД (повторяют ограничения таблицы) ---
    QString whenIso, error;
    if (!parseAccidentTime(values.value(QStringLiteral("Дата и время")), whenIso, error)) {
        setError(error);
        return false;
    }

    const QString type = values.value(QStringLiteral("Тип ДТП")).toString().trimmed();
    if (!accidentTypes().contains(type)) {
        setError(tr("Неизвестный тип ДТП"));
        return false;
    }
    const QString severity = values.value(QStringLiteral("Степень тяжести")).toString().trimmed();
    if (!severities().contains(severity)) {
        setError(tr("Неизвестная степень тяжести"));
        return false;
    }

    const QString house = values.value(QStringLiteral("Дом")).toString().trimmed();
    static const QRegularExpression houseRx(QStringLiteral("^[0-9]+[а-яА-Я]?$"));
    if (!house.isEmpty() && (house.size() > 10 || !houseRx.match(house).hasMatch())) {
        setError(tr("Номер дома: цифры и не более одной русской буквы (например, 25А)"));
        return false;
    }

    const QString description = values.value(QStringLiteral("Описание")).toString().trimmed();
    if (description.size() > 1000) {
        setError(tr("Описание не должно быть длиннее 1000 символов"));
        return false;
    }

    // Участники: уникальные непустые госномера
    QStringList plates;
    for (const QVariant &v : values.value(QStringLiteral("Участники")).toList()) {
        QString plate = v.toString().trimmed();
        if (plate.isEmpty())
            continue;
        QString plateError;
        if (!InputCheck::plate(plate, plateError)) {   // chk_авто_госномер
            setError(tr("Участник «%1»: %2").arg(plate, plateError));
            return false;
        }
        if (!plates.contains(plate))
            plates << plate;
    }
    if (plates.size() > 50) {
        setError(tr("Слишком много участников ДТП (не более 50)"));
        return false;
    }
    if (plates.isEmpty()) {
        setError(tr("Добавьте хотя бы одного участника ДТП"));
        return false;
    }

    const bool fled = values.value(QStringLiteral("Виновник скрылся")).toString().trimmed()
                      == QStringLiteral("Да");

    // --- один запрос: ДТП и все его участники записываются вместе (всё или ничего) ---
    SqlParams p;
    const QString inspector = QStringLiteral("CAST(%1 AS integer)")
                                  .arg(p.add(idOrNull(values, QStringLiteral("id_Инспектора"))));
    const QString street = QStringLiteral("CAST(%1 AS integer)")
                               .arg(p.add(idOrNull(values, QStringLiteral("id_Улицы"))));
    const QString city = QStringLiteral("CAST(%1 AS integer)")
                             .arg(p.add(idOrNull(values, QStringLiteral("id_Города"))));
    const QString houseExpr = QStringLiteral("CAST(%1 AS text)")
                                  .arg(p.add(house.isEmpty() ? nullText() : QVariant(house)));
    const QString whenExpr = QStringLiteral("CAST(%1 AS timestamp)").arg(p.add(whenIso));
    const QString typeExpr = QStringLiteral("CAST(%1 AS text)").arg(p.add(type));
    const QString severityExpr = QStringLiteral("CAST(%1 AS text)").arg(p.add(severity));
    const QString descExpr = QStringLiteral("CAST(%1 AS text)")
                                 .arg(p.add(description.isEmpty() ? nullText() : QVariant(description)));
    const QString fledExpr = QStringLiteral("CAST(%1 AS boolean)").arg(p.add(fled));
    const QString platesExpr = QStringLiteral("CAST(%1 AS text)").arg(p.add(plates.join(QLatin1Char(','))));

    const QString sql = QStringLiteral(
        "WITH d AS ("
        "INSERT INTO maindatabase.\"ДТП\" (\"id_Инспектора\", \"id_Улицы\", \"id_Города\", "
        "\"Номер_ближайшего_дома\", \"Дата_и_время_ДТП\", \"Тип_ДТП\", \"Степень_тяжести\", "
        "\"Описание\", \"Виновник_скрылся\") "
        "VALUES (%1, %2, %3, %4, %5, %6, %7, %8, %9) RETURNING id) "
        "INSERT INTO maindatabase.\"Участники_ДТП\" (\"id_Автомобиля\", \"id_ДТП\") "
        "SELECT x, d.id FROM d CROSS JOIN unnest(string_to_array(%10, ',')) AS x")
        .arg(inspector, street, city, houseExpr, whenExpr, typeExpr, severityExpr, descExpr,
             fledExpr, platesExpr);

    return run(sql, p.map);
}

bool AccidentsBackend::editRow(int, const QVariantMap &)
{
    setError(tr("Изменение ДТП в этом разделе не предусмотрено"));
    return false;
}

bool AccidentsBackend::removeRow(int)
{
    setError(tr("Удаление ДТП в этом разделе не предусмотрено"));
    return false;
}

void AccidentsBackend::loadParticipants(int accidentId)
{
    if (!canSelect()) {
        setError(tr("Недостаточно прав для чтения"));
        return;
    }
    if (accidentId <= 0) {
        setError(tr("Не указан идентификатор ДТП"));
        return;
    }
    QVariantMap params;
    params.insert(QStringLiteral(":accidentId"), accidentId);
    const QByteArray sql = QByteArrayLiteral(
        "SELECT u.\"id_Автомобиля\" AS \"Гос. номер\", "
        "COALESCE(br.\"Название\", '') AS \"Марка\", "
        "COALESCE(mo.\"Название\", '') AS \"Модель\", "
        "COALESCE(CAST(a.\"Тип\" AS text), '') AS \"Тип ТС\", "
        "COALESCE(a.\"Цвет\", '') AS \"Цвет\" "
        "FROM maindatabase.\"Участники_ДТП\" u "
        "LEFT JOIN maindatabase.\"Автомобиль\" a ON a.\"Гос_номер\" = u.\"id_Автомобиля\" "
        "LEFT JOIN maindatabase.\"Модель\" mo ON mo.id = a.\"id_Модели\" "
        "LEFT JOIN maindatabase.\"Марка\" br ON br.id = mo.\"id_Марки\" "
        "WHERE u.\"id_ДТП\" = :accidentId ORDER BY u.id");
    const int id = getContext().executeQuery(this, sql.constData(), &params,
                                             &AccidentsBackend::participantsCallback, MAINSCHEMA);
    if (id == -1)
        setError(tr("Не удалось отправить запрос"));
}

void AccidentsBackend::clearParticipants()
{
    m_participants->setData(QVariantList());
}

void AccidentsBackend::participantsCallback(void *user, int, const QVariantList &rows, const char *error)
{
    AccidentsBackend *self = static_cast<AccidentsBackend *>(user);
    if (error) {
        self->setError(QString::fromUtf8(error));
        return;
    }
    self->m_participants->setData(rows);
    emit self->participantsLoaded();
}

void AccidentsBackend::searchCars(const QString &text)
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
                                             &AccidentsBackend::carsSearchCallback, MAINSCHEMA);
    if (id == -1)
        setError(tr("Не удалось отправить запрос"));
}

void AccidentsBackend::carsSearchCallback(void *user, int, const QVariantList &rows, const char *error)
{
    AccidentsBackend *self = static_cast<AccidentsBackend *>(user);
    if (error) {
        self->setError(QString::fromUtf8(error));
        return;
    }
    self->m_carsSearch->setData(rows);
    emit self->carsSearchLoaded();
}

void AccidentsBackend::runLookup(const char *sql, ResultFn callback)
{
    QVariantMap params;
    const int id = getContext().executeQuery(this, sql, &params, callback, MAINSCHEMA);
    if (id == -1)
        setError(tr("Не удалось отправить запрос"));
}

void AccidentsBackend::loadLookups()
{
    if (!canSelect()) {
        setError(tr("Недостаточно прав для чтения"));
        return;
    }
    runLookup("SELECT id, \"Название\" FROM maindatabase.\"Город\" ORDER BY \"Название\"",
              &AccidentsBackend::citiesCallback);
    runLookup("SELECT id, \"Название\" FROM maindatabase.\"Улица\" ORDER BY \"Название\"",
              &AccidentsBackend::streetsCallback);
    runLookup("SELECT id, btrim(concat_ws(' ', \"Фамилия\", \"Имя\", \"Отчество\")) "
              "|| ' (' || CAST(\"Звание\" AS text) || ')' AS \"Инспектор\" "
              "FROM maindatabase.\"Инспектор\" ORDER BY \"Фамилия\", \"Имя\"",
              &AccidentsBackend::inspectorsCallback);
}

void AccidentsBackend::citiesCallback(void *user, int, const QVariantList &rows, const char *error)
{
    AccidentsBackend *self = static_cast<AccidentsBackend *>(user);
    if (error) {
        self->setError(QString::fromUtf8(error));
        return;
    }
    self->m_cities->setData(rows);
    emit self->citiesLoaded();
}

void AccidentsBackend::streetsCallback(void *user, int, const QVariantList &rows, const char *error)
{
    AccidentsBackend *self = static_cast<AccidentsBackend *>(user);
    if (error) {
        self->setError(QString::fromUtf8(error));
        return;
    }
    self->m_streets->setData(rows);
    emit self->streetsLoaded();
}

void AccidentsBackend::inspectorsCallback(void *user, int, const QVariantList &rows, const char *error)
{
    AccidentsBackend *self = static_cast<AccidentsBackend *>(user);
    if (error) {
        self->setError(QString::fromUtf8(error));
        return;
    }
    self->m_inspectors->setData(rows);
    emit self->inspectorsLoaded();
}

// Фабрика для меню: systemval.menu.func_name = 'Accidents'
MODULE_EXPORT void *Accidents(Context ctx)
{
    return static_cast<void *>(new AccidentsBackend(ctx));
}
