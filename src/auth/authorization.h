#ifndef AUTHORIZATION_H
#define AUTHORIZATION_H

#include <QObject>
#include <QVariant>
#include <QHash>
#include <QtQml/qqmlregistration.h>

class QQmlEngine;
class QJSEngine;

class Authorization : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

    Q_PROPERTY(QVariantList menuTree READ menuTree NOTIFY menuTreeChanged)
    Q_PROPERTY(QString currentLogin READ currentLogin NOTIFY currentLoginChanged)
public:
    enum AuthStatus {
        OK = 0,
        LOGIN_NOT_FOUND = 1,
        PASSWORD_INCORRECT = 2,
        BLOCKED = 3,
        SERVER_ERROR= 4,
        UNKOWN_ERROR = 5,
    };
    Q_ENUM(AuthStatus)

    static Authorization& instance();
    static Authorization* create(QQmlEngine *, QJSEngine *);

    QVariantList menuTree() const { return m_menuTree; }

    QString currentLogin() const { return m_currentLogin; }

    static void executeCallback(void *user, int requestId,
                                const QVariantList &rows, const char *error);
    static void onConnectCheckResult(void* user, int requestId, const QVariantList &rows, const char* error);

    int getRightsToModule(int moduleNumber);

    int executeQueryAsync(const QString &sql, const QVariantMap &params);

    Q_INVOKABLE AuthStatus authorize(const QString &password, const QString &DBHashpassword);

    Q_INVOKABLE bool haveRightsToModule(int moduleNumber, int type); // 1 - r , 2 - w, 4 - e, 8 - d

    Q_INVOKABLE int initConnectionAsync();

    Q_INVOKABLE int takePassword(const QVariantMap &params);

    Q_INVOKABLE int takeMenuList();

    Q_INVOKABLE int takeRights(const QVariantMap &params);

    Q_INVOKABLE void setMenuList(const QVariantList &data);

    Q_INVOKABLE void setRights(const QVariantList &data);

    Q_INVOKABLE void logout();

signals:
    void queryFinished(int requestId, const QVariantList& data);
    void queryError(int requestId, const QString& error);
    void connectionSuccess();
    void connectionFailed(const QString &error);
    void menuTreeChanged();
    void currentLoginChanged();
private:
    explicit Authorization(QObject *parent = nullptr) {}
    QString m_currentLogin = "";
    QVariantList m_menuTree;
    QHash<int, int> userRights; // id_menu + битовая маска прав
};

#endif