#include "personBackend.h"
#include "ownersCommon.h"
#include "inputCheck.h"

#include <QRegularExpression>

using namespace OwnersSql;

// Водительские удостоверения физического лица (карточка ВУ поверх интерфейса):
// ВУ (id_ФизЛица, Номер_ВУ, Дата_выдачи) и открытые категории - Открытые_категории_ВУ -> Категория_ВУ.

namespace {

// Категории из values["Категории"]: список ["B", "C"] или строка "B, C"
QStringList parseCategories(const QVariant &v)
{
    QStringList result;
    const int type = v.metaType().id();
    if (type == QMetaType::QString) {
        result = v.toString().split(QRegularExpression(QStringLiteral("[,;\\s]+")),
                                    Qt::SkipEmptyParts);
    } else {
        result = v.toStringList();
    }
    QStringList clean;
    for (const QString &name : std::as_const(result)) {
        const QString t = name.trimmed();
        if (!t.isEmpty() && !clean.contains(t))
            clean << t;
    }
    return clean;
}

// Категории только из справочника: неизвестные не пропускаем молча, а сообщаем об ошибке
bool unknownCategory(const QStringList &cats, QString &name)
{
    for (const QString &c : cats) {
        if (!InputCheck::licenseCategories().contains(c)) {
            name = c;
            return true;
        }
    }
    return false;
}

} // namespace

void PersonBackend::setLicenseError(const QString &error)
{
    if (m_licenseError == error)
        return;
    m_licenseError = error;
    emit licenseErrorChanged();
}

void PersonBackend::licenseSelectCallback(void *user, int, const QVariantList &rows, const char *error)
{
    PersonBackend *self = static_cast<PersonBackend *>(user);
    if (error) {
        self->setLicenseError(QString::fromUtf8(error));
        return;
    }
    self->m_licenses->setData(rows);
    self->setLicenseError(QString());
    emit self->licensesLoaded();
}

// После успешного изменения ВУ перечитываем удостоверения лица
void PersonBackend::licenseModifyCallback(void *user, int, const QVariantList &, const char *error)
{
    PersonBackend *self = static_cast<PersonBackend *>(user);
    if (error) {
        self->setLicenseError(QString::fromUtf8(error));
        return;
    }
    if (self->m_licensePerson >= 0)
        self->loadLicenses(self->m_licensePerson);   // при успехе сбросит ошибку
    else
        self->setLicenseError(QString());
}

void PersonBackend::categoriesCallback(void *user, int, const QVariantList &rows, const char *error)
{
    PersonBackend *self = static_cast<PersonBackend *>(user);
    if (error) {
        self->m_categoriesLoaded = false;
        self->setLicenseError(QString::fromUtf8(error));
        return;
    }
    self->m_categories->setData(rows);
}

void PersonBackend::loadCategories()
{
    if (!canSelect()) {
        setLicenseError(tr("Недостаточно прав для чтения"));
        return;
    }
    m_categoriesLoaded = true;   // сбросится в callback при ошибке
    QVariantMap params;
    const QByteArray sql = QByteArrayLiteral(
        "SELECT id, \"Название\" FROM maindatabase.\"Категория_ВУ\" ORDER BY id");
    const int id = getContext().executeQuery(this, sql.constData(), &params,
                                             &PersonBackend::categoriesCallback, MAINSCHEMA);
    if (id == -1) {
        m_categoriesLoaded = false;
        setLicenseError(tr("Не удалось отправить запрос"));
    }
}

void PersonBackend::loadLicenses(int personId)
{
    if (!canSelect()) {
        setLicenseError(tr("Недостаточно прав для чтения"));
        return;
    }
    if (!m_categoriesLoaded)
        loadCategories();

    m_licensePerson = personId;
    QVariantMap params;
    params.insert(QStringLiteral(":id"), personId);
    const QByteArray sql = QString::fromUtf8(R"sql(
SELECT l.id,
       l."Номер_ВУ",
       to_char(l."Дата_выдачи", 'DD.MM.YYYY') AS "Дата_выдачи",
       COALESCE((SELECT string_agg(k."Название", ', ' ORDER BY k.id)
                 FROM maindatabase."Открытые_категории_ВУ" oc
                 JOIN maindatabase."Категория_ВУ" k ON k.id = oc."id_Категория_ВУ"
                 WHERE oc."id_ВУ" = l.id), '') AS "Категории"
FROM maindatabase."ВУ" l
WHERE l."id_ФизЛица" = :id
ORDER BY l.id
)sql").toUtf8();
    const int id = getContext().executeQuery(this, sql.constData(), &params,
                                             &PersonBackend::licenseSelectCallback, MAINSCHEMA);
    if (id == -1)
        setLicenseError(tr("Не удалось отправить запрос"));
}

void PersonBackend::clearLicenses()
{
    m_licensePerson = -1;
    m_licenses->setData(QVariantList());
    setLicenseError(QString());
}

bool PersonBackend::runLicense(const QString &sql, const QVariantMap &params)
{
    const QByteArray utf8 = sql.toUtf8();
    const int id = getContext().executeQuery(this, utf8.constData(), &params,
                                             &PersonBackend::licenseModifyCallback, MAINSCHEMA);
    if (id == -1) {
        setLicenseError(tr("Не удалось отправить запрос"));
        return false;
    }
    return true;
}

bool PersonBackend::addLicense(int personId, const QVariantMap &values)
{
    if (!canAdd()) {
        setLicenseError(tr("Недостаточно прав для добавления"));
        return false;
    }
    QString number = values.value(QStringLiteral("Номер_ВУ")).toString().trimmed();
    if (number.isEmpty()) {
        setLicenseError(tr("Не заполнено поле: Номер_ВУ"));
        return false;
    }
    QString date, checkError;
    if (!InputCheck::licenseNumber(number, checkError)) {   // chk_ВУ_номер
        setLicenseError(checkError);
        return false;
    }
    if (!parseDate(values.value(QStringLiteral("Дата_выдачи")), date)) {
        setLicenseError(tr("Неверная дата в поле: Дата_выдачи"));
        return false;
    }
    if (!InputCheck::pastDate(QStringLiteral("Дата_выдачи"), date, checkError)) {   // chk_ВУ_дата
        setLicenseError(checkError);
        return false;
    }
    const QStringList cats = parseCategories(values.value(QStringLiteral("Категории")));
    if (cats.isEmpty()) {
        setLicenseError(tr("Укажите хотя бы одну категорию"));
        return false;
    }
    if (QString bad; unknownCategory(cats, bad)) {
        setLicenseError(tr("Неизвестная категория: %1. Допустимо: %2")
                            .arg(bad, InputCheck::licenseCategories().join(QStringLiteral(", "))));
        return false;
    }

    m_licensePerson = personId;
    SqlParams p;
    const QString person = p.add(personId), num = p.add(number), dt = p.add(date);
    const QString names = p.inList(cats);
    // ВУ и его категории - одним запросом. Названия, которых нет в справочнике, пропускаются
    const QString sql = QStringLiteral(
        "WITH l AS (INSERT INTO maindatabase.\"ВУ\" (\"id_ФизЛица\", \"Номер_ВУ\", \"Дата_выдачи\") "
        "VALUES (%1, %2, CAST(%3 AS date)) RETURNING id) "
        "INSERT INTO maindatabase.\"Открытые_категории_ВУ\" (\"id_ВУ\", \"id_Категория_ВУ\") "
        "SELECT l.id, k.id FROM l, maindatabase.\"Категория_ВУ\" k WHERE k.\"Название\" IN %4")
        .arg(person, num, dt, names);
    return runLicense(sql, p.map);
}

bool PersonBackend::editLicense(int licenseId, const QVariantMap &values)
{
    if (!canEdit()) {
        setLicenseError(tr("Недостаточно прав для изменения"));
        return false;
    }
    QString number = values.value(QStringLiteral("Номер_ВУ")).toString().trimmed();
    if (number.isEmpty()) {
        setLicenseError(tr("Не заполнено поле: Номер_ВУ"));
        return false;
    }
    QString date, checkError;
    if (!InputCheck::licenseNumber(number, checkError)) {   // chk_ВУ_номер
        setLicenseError(checkError);
        return false;
    }
    if (!parseDate(values.value(QStringLiteral("Дата_выдачи")), date)) {
        setLicenseError(tr("Неверная дата в поле: Дата_выдачи"));
        return false;
    }
    if (!InputCheck::pastDate(QStringLiteral("Дата_выдачи"), date, checkError)) {   // chk_ВУ_дата
        setLicenseError(checkError);
        return false;
    }

    SqlParams p;
    const QString num = p.add(number), dt = p.add(date), id = p.add(licenseId);

    if (!values.contains(QStringLiteral("Категории"))) {
        const QString sql = QStringLiteral(
            "UPDATE maindatabase.\"ВУ\" SET \"Номер_ВУ\" = %1, \"Дата_выдачи\" = CAST(%2 AS date) "
            "WHERE id = %3").arg(num, dt, id);
        return runLicense(sql, p.map);
    }

    const QStringList cats = parseCategories(values.value(QStringLiteral("Категории")));
    if (cats.isEmpty()) {
        setLicenseError(tr("Укажите хотя бы одну категорию"));
        return false;
    }
    if (QString bad; unknownCategory(cats, bad)) {
        setLicenseError(tr("Неизвестная категория: %1. Допустимо: %2")
                            .arg(bad, InputCheck::licenseCategories().join(QStringLiteral(", "))));
        return false;
    }

    // Набор категорий заменяется без пересечения строк: лишние удаляются, недостающие
    // добавляются (удалять и вставлять одну и ту же пару в одном запросе нельзя - unique)
    const QString idDel = p.add(licenseId), idChk = p.add(licenseId);
    const QString keepNames = p.inList(cats);
    const QString insNames = p.inList(cats);
    const QString sql = QStringLiteral(
        "WITH u AS (UPDATE maindatabase.\"ВУ\" SET \"Номер_ВУ\" = %1, \"Дата_выдачи\" = CAST(%2 AS date) "
        "WHERE id = %3 RETURNING id), "
        "d AS (DELETE FROM maindatabase.\"Открытые_категории_ВУ\" WHERE \"id_ВУ\" = %4 "
        "AND \"id_Категория_ВУ\" NOT IN (SELECT k.id FROM maindatabase.\"Категория_ВУ\" k "
        "WHERE k.\"Название\" IN %5)) "
        "INSERT INTO maindatabase.\"Открытые_категории_ВУ\" (\"id_ВУ\", \"id_Категория_ВУ\") "
        "SELECT u.id, k.id FROM u, maindatabase.\"Категория_ВУ\" k WHERE k.\"Название\" IN %6 "
        "AND NOT EXISTS (SELECT 1 FROM maindatabase.\"Открытые_категории_ВУ\" oc "
        "WHERE oc.\"id_ВУ\" = %7 AND oc.\"id_Категория_ВУ\" = k.id)")
        .arg(num, dt, id, idDel, keepNames, insNames, idChk);
    return runLicense(sql, p.map);
}

bool PersonBackend::removeLicense(int licenseId)
{
    if (!canDelete()) {
        setLicenseError(tr("Недостаточно прав для удаления"));
        return false;
    }
    SqlParams p;
    const QString cats = p.add(licenseId), lic = p.add(licenseId);
    const QString sql = QStringLiteral(
        "WITH d AS (DELETE FROM maindatabase.\"Открытые_категории_ВУ\" WHERE \"id_ВУ\" = %1) "
        "DELETE FROM maindatabase.\"ВУ\" WHERE id = %2").arg(cats, lic);
    return runLicense(sql, p.map);
}

bool PersonBackend::addLicenseCategory(int licenseId, const QString &category)
{
    if (!canAdd()) {
        setLicenseError(tr("Недостаточно прав для добавления"));
        return false;
    }
    const QString name = category.trimmed();
    if (name.isEmpty()) {
        setLicenseError(tr("Укажите категорию"));
        return false;
    }
    if (!InputCheck::licenseCategories().contains(name)) {
        setLicenseError(tr("Неизвестная категория: %1. Допустимо: %2")
                            .arg(name, InputCheck::licenseCategories().join(QStringLiteral(", "))));
        return false;
    }

    SqlParams p;
    const QString lic = p.add(licenseId), cat = p.add(name), chk = p.add(licenseId);
    const QString sql = QStringLiteral(
        "INSERT INTO maindatabase.\"Открытые_категории_ВУ\" (\"id_ВУ\", \"id_Категория_ВУ\") "
        "SELECT CAST(%1 AS integer), k.id FROM maindatabase.\"Категория_ВУ\" k "
        "WHERE k.\"Название\" = %2 "
        "AND NOT EXISTS (SELECT 1 FROM maindatabase.\"Открытые_категории_ВУ\" oc "
        "WHERE oc.\"id_ВУ\" = %3 AND oc.\"id_Категория_ВУ\" = k.id)").arg(lic, cat, chk);
    return runLicense(sql, p.map);
}
