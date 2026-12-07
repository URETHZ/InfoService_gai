#ifndef CHANGEPASSWORDBACKEND_H
#define CHANGEPASSWORDBACKEND_H

#include <QObject>
#include <QString>
#include "moduleAPI.h"
#include "defenitions.h"

// Смена пароля текущего пользователя (пункт меню «Разное -> Сменить пароль», MAIN.dll).
// Порядок работы changePassword(login, старый, новый):
//   1. из systemval.users читается сохранённый хеш «соль:хеш»;
//   2. старый пароль проверяется тем же Argon2id, что и при входе;
//   3. для нового пароля создаётся новая соль и хеш, пароль обновляется в БД.
// Результат: сигнал passwordChanged() или текст в errorText. Пока идёт операция, busy == true.
// Нужно право «Редактировать» (E) на пункт меню.
class ChangePasswordBackend : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(QString errorText READ errorText NOTIFY errorTextChanged)
    Q_PROPERTY(bool canChange READ canChange CONSTANT)
public:
    explicit ChangePasswordBackend(Context ctx) : m_ctx(ctx) {}

    bool busy() const { return m_busy; }
    QString errorText() const { return m_error; }
    bool canChange() const { return (m_ctx.userRights & 4) != 0; }

    Q_INVOKABLE bool changePassword(const QString &login, const QString &oldPassword,
                                    const QString &newPassword);

signals:
    void busyChanged();
    void errorTextChanged();
    void passwordChanged();

private:
    static void checkCallback(void *user, int, const QVariantList &rows, const char *error);
    static void updateCallback(void *user, int, const QVariantList &rows, const char *error);

    void setBusy(bool busy);
    void setError(const QString &error);
    void fail(const QString &error);   // ошибка: сбросить секреты, снять busy
    void clearSecrets();

    Context m_ctx;
    bool m_busy = false;
    QString m_error;
    QString m_login;
    QString m_oldPassword;
    QString m_newPassword;
    QString m_oldStored;   // хеш «соль:хеш» из БД, по нему обновляем строку
};

#endif // CHANGEPASSWORDBACKEND_H
