

#include <QRandomGenerator>
#include <QtSql/QSqlQuery>
#include <QtSql/QSqlError>
#include <QCoreApplication>
#include <QThread>
#include <QJSEngine>
#include <QSettings>
#include <QStandardPaths>
#include <QDir>

#include "appSettings.h"
#include "authorization.h"
#include "hexByArgon2.h"
#include "queryManager.h"
#include "defenitions.h"
#include "languageManager.h"

// Метод авторизации после запроса в БД
Authorization::AuthStatus Authorization::authorize(const QString &password, const QString &DBHashpassword) {
    if(!DBHashpassword.isEmpty()) {
        QStringList parts = DBHashpassword.split(':');
        if (parts.size() != 2) {
            return Authorization::AuthStatus::UNKOWN_ERROR;
        }

        QString dbSalt = parts[0]; // Соль из базы
        QString dbHash = parts[1]; // Эталонный хеш из базы
        QString newHash = gethashPasswordbySalt(password, dbSalt);

        if (newHash == dbHash) {
            return Authorization::AuthStatus::OK;
        }
        return Authorization::AuthStatus::PASSWORD_INCORRECT;
    }
    else {
        return Authorization::AuthStatus::LOGIN_NOT_FOUND;
    }
}

bool Authorization::haveRightsToModule(int moduleNumber, int type)
{
    int rights = userRights.value(moduleNumber, 0);
    return (rights & type) != 0;
}
int Authorization::getRightsToModule(int moduleNumber) {
    return userRights.value(moduleNumber, 0);
}

// Singleton
Authorization& Authorization::instance() {
    static Authorization auth;
    return auth;
}

// Singleton для QML
Authorization *Authorization::create(QQmlEngine *, QJSEngine *)
{
    QJSEngine::setObjectOwnership(&instance(), QJSEngine::CppOwnership);
    return &instance();
}
// Устнановка соединеня с БД для окна авторизации

int Authorization::initConnectionAsync() {
    return QueryManager::instance().execute(
                    SYSTEMSHEMA,
                    "SELECT 1",
                    {},
                    &Authorization::onConnectCheckResult,
                    this,
                    AppSettings::instance().serverIp(),
                    AppSettings::instance().serverPort()
                    );
}

void Authorization::onConnectCheckResult(void* user, int requestId, const QVariantList &rows, const char* error) {
    Authorization* self = static_cast<Authorization*>(user);
    if (error) {
        emit self->connectionFailed(QString::fromUtf8(error));
    } else {
        emit self->connectionSuccess();
    }
}

// Вызов SQL выражения в потоке
int Authorization::executeQueryAsync(const QString &sql, const QVariantMap &params) {
    return QueryManager::instance().execute(
            SYSTEMSHEMA,
            sql,
            params,
            &Authorization::executeCallback,
            this,
            AppSettings::instance().serverIp(),
            AppSettings::instance().serverPort()
            );
}

// Результат SQL-запросов
void Authorization::executeCallback(void *user, int requestId,
                            const QVariantList &data, const char *error) {
    Authorization* self = static_cast<Authorization*>(user);
    if (error != nullptr) {
        emit self->queryError(requestId, QString::fromUtf8(error));
    } else {
        emit self->queryFinished(requestId, data);
    }
}

int Authorization::takePassword(const QVariantMap &params) {
    return Authorization::executeQueryAsync(
                                        "SELECT password "
                                        "FROM \"systemval\".users "
                                        "WHERE username = :login", params);
}

int Authorization::takeMenuList() {
    return Authorization::executeQueryAsync("SELECT * FROM systemval.menu ORDER BY parent_id, sort_order", {});
}

int Authorization::takeRights(const QVariantMap &params) {

    m_currentLogin = params.value(":login").toString();
    emit currentLoginChanged();

    return Authorization::executeQueryAsync(
                                         "SELECT r.menu_id, "
                                         "COALESCE(r.r, false) AS r,"
                                         "COALESCE(r.w, false) AS w, "
                                         "COALESCE(r.e, false) AS e, "
                                         "COALESCE(r.d, false) AS d "
                                         "FROM systemval.rights AS r "
                                         "RIGHT JOIN systemval.users AS u ON r.user_id = u.user_id "
                                         "WHERE u.username = :login ", params);

}

int Authorization::takeSettings(const QVariantMap &params) {
    // LEFT JOIN: у нового пользователя строки в user_settings может ещё не быть
    return Authorization::executeQueryAsync(
                                         "SELECT s.theme, s.font_size, s.language, s.confirm_delete, "
                                         "s.auto_lock_min, s.export_dir "
                                         "FROM systemval.users AS u "
                                         "LEFT JOIN systemval.user_settings AS s ON s.user_id = u.user_id "
                                         "WHERE u.username = :login", params);
}

static QVariantMap buildNode(int id,
                             const QHash<int, QVariantMap> &nodes,
                             const QHash<int, QList<int>> &childIds)
{
    QVariantMap node = nodes.value(id);
    QVariantList children;
    for (int childId : childIds.value(id))
        children.append(buildNode(childId, nodes, childIds));
    node["childrens"] = children;
    return node;
}

void Authorization::setMenuList(const QVariantList &data)
{
    QHash<int, QVariantMap> nodes;
    QHash<int, QList<int>> childIds;   // parent_id -> id детей (порядок как в запросе, т.е. по sort_order)

    for (const QVariant &item : data) {
        QVariantMap row = item.toMap();
        int id = row.value("menu_id").toInt();
        nodes.insert(id, row);
        childIds[row.value("parent_id").toInt()].append(id);
    }

    QVariantList tree;
    for (int rootId : childIds.value(0))
        tree.append(buildNode(rootId, nodes, childIds));

    m_menuTree = tree;
    emit menuTreeChanged();
}

void Authorization::setRights(const QVariantList &data) {
    for(const QVariant &item : data ) {
        QVariantMap query = item.toMap();
        int mask = 0;
        if (query.value("r").toBool()) mask |= 1; // Read
        if (query.value("w").toBool()) mask |= 2; // Write
        if (query.value("e").toBool()) mask |= 4; // Edit
        if (query.value("d").toBool()) mask |= 8; // Delete
        userRights.insert(query.value("menu_id").toInt(), mask);
    }
}
// Зеркало настроек в settings.ini (группа user/, как в SettingsBackend::persistLocal),
// чтобы экран входа открывался на последнем выбранном языке даже без БД
static void persistLocalSetting(const QString &key, const QVariant &value)
{
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::AppConfigLocation);
    QDir().mkpath(dir);
    QSettings s(dir + QStringLiteral("/settings.ini"), QSettings::IniFormat);
    s.setValue(QStringLiteral("user/") + key, value);
}

static QVariant valueOrDefault(const QVariant &v, const QVariant &def)
{
    return (v.isValid() && !v.isNull()) ? v : def;
}

void Authorization::setSettings(const QVariantList &data)
{
    const QVariantMap row = data.isEmpty() ? QVariantMap() : data.first().toMap();

    m_theme         = valueOrDefault(row.value("theme"),          QStringLiteral("dark")).toString();
    m_fontSize      = valueOrDefault(row.value("font_size"),      14).toInt();
    m_language      = valueOrDefault(row.value("language"),       QStringLiteral("ru")).toString();
    m_confirmDelete = valueOrDefault(row.value("confirm_delete"), true).toBool();
    m_autoLockMin   = valueOrDefault(row.value("auto_lock_min"),  0).toInt();
    m_exportDir     = valueOrDefault(row.value("export_dir"),     QString()).toString();

    persistLocalSetting(QStringLiteral("theme"),         m_theme);
    persistLocalSetting(QStringLiteral("fontSize"),      m_fontSize);
    persistLocalSetting(QStringLiteral("language"),      m_language);
    persistLocalSetting(QStringLiteral("confirmDelete"), m_confirmDelete);
    persistLocalSetting(QStringLiteral("autoLockMin"),   m_autoLockMin);
    persistLocalSetting(QStringLiteral("exportDir"),     m_exportDir);

    // Язык применяем сразу: к моменту открытия главного окна все qsTr()/tr() уже на нём
    LanguageManager::instance().apply(m_language);

    emit userSettingsChanged();
}

void Authorization::logout(){
    m_menuTree = {};
    userRights = {};
    m_currentLogin = "";
    QueryManager::instance().closeAsyncConnections();
}