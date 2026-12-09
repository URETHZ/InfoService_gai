#include <QStringList>
#include <QVariantMap>
#include "changePasswordBackend.h"
#include "defenitions.h"
#include "hexByArgon2.h"

namespace {
// Требования к новому паролю (меняются здесь)
const int kMinPasswordLength = 6;   // как при восстановлении пароля
const int kMaxPasswordLength = 64;
}

MODULE_EXPORT int moduleApiVersion()
{
    return MODULE_API_VERSION;
}

void ChangePasswordBackend::setBusy(bool busy)
{
    if (m_busy == busy)
        return;
    m_busy = busy;
    emit busyChanged();
}

void ChangePasswordBackend::setError(const QString &error)
{
    if (m_error == error)
        return;
    m_error = error;
    emit errorTextChanged();
}

void ChangePasswordBackend::clearSecrets()
{
    m_oldPassword.clear();
    m_newPassword.clear();
    m_oldStored.clear();
}

void ChangePasswordBackend::fail(const QString &error)
{
    clearSecrets();
    setBusy(false);
    setError(error);
}

bool ChangePasswordBackend::changePassword(const QString &login, const QString &oldPassword,
                                           const QString &newPassword)
{
    if (m_busy)
        return false;
    if (!canChange()) {
        setError(tr("Недостаточно прав для смены пароля"));
        return false;
    }
    if (login.trimmed().isEmpty()) {
        setError(tr("Не удалось определить текущего пользователя"));
        return false;
    }
    if (oldPassword.isEmpty() || newPassword.isEmpty()) {
        setError(tr("Введите старый и новый пароль"));
        return false;
    }
    if (oldPassword == newPassword) {
        setError(tr("Новый пароль должен отличаться от старого"));
        return false;
    }
    // Требования к новому паролю (старый не проверяем: он мог быть задан по прежним правилам)
    if (newPassword.size() < kMinPasswordLength) {
        setError(tr("Новый пароль слишком короткий: не менее %1 символов").arg(kMinPasswordLength));
        return false;
    }
    if (newPassword.size() > kMaxPasswordLength) {
        setError(tr("Новый пароль слишком длинный: не более %1 символов").arg(kMaxPasswordLength));
        return false;
    }
    if (newPassword != newPassword.trimmed()) {
        setError(tr("Пароль не должен начинаться или заканчиваться пробелом"));
        return false;
    }
    if (newPassword.compare(login.trimmed(), Qt::CaseInsensitive) == 0) {
        setError(tr("Пароль не должен совпадать с логином"));
        return false;
    }

    m_login = login;
    m_oldPassword = oldPassword;
    m_newPassword = newPassword;
    setError(QString());
    setBusy(true);

    QVariantMap params;
    params.insert(QStringLiteral(":login"), m_login);
    const int id = m_ctx.executeQuery(this,
        "SELECT password FROM systemval.users WHERE username = :login",
        &params, &ChangePasswordBackend::checkCallback, SYSTEMSHEMA);
    if (id == -1) {
        fail(tr("Не удалось отправить запрос"));
        return false;
    }
    return true;
}

// Шаг 1: хеш из БД получен - проверяем старый пароль и отправляем новый хеш
void ChangePasswordBackend::checkCallback(void *user, int, const QVariantList &rows, const char *error)
{
    ChangePasswordBackend *self = static_cast<ChangePasswordBackend *>(user);
    if (error) {
        self->fail(QString::fromUtf8(error));
        return;
    }
    if (rows.isEmpty()) {
        self->fail(tr("Пользователь не найден"));
        return;
    }

    const QString stored = rows.first().toMap().value(QStringLiteral("password")).toString();
    const QStringList parts = stored.split(':');
    if (parts.size() != 2) {
        self->fail(tr("Сохранённый пароль имеет неизвестный формат"));
        return;
    }
    if (gethashPasswordbySalt(self->m_oldPassword, parts[0]) != parts[1]) {
        self->fail(tr("Неверный старый пароль"));
        return;
    }

    self->m_oldStored = stored;
    const QString newStored = hashPassword(self->m_newPassword);   // новая случайная соль

    // WHERE password = старый хеш: если пароль успели сменить в другом месте, строка не обновится
    QVariantMap params;
    params.insert(QStringLiteral(":login"), self->m_login);
    params.insert(QStringLiteral(":new"), newStored);
    params.insert(QStringLiteral(":old"), self->m_oldStored);
    const int id = self->m_ctx.executeQuery(self,
        "UPDATE systemval.users SET password = :new "
        "WHERE username = :login AND password = :old RETURNING user_id",
        &params, &ChangePasswordBackend::updateCallback, SYSTEMSHEMA);
    if (id == -1)
        self->fail(tr("Не удалось отправить запрос"));
}

// Шаг 2: пароль обновлён
void ChangePasswordBackend::updateCallback(void *user, int, const QVariantList &rows, const char *error)
{
    ChangePasswordBackend *self = static_cast<ChangePasswordBackend *>(user);
    if (error) {
        self->fail(QString::fromUtf8(error));
        return;
    }
    if (rows.isEmpty()) {
        self->fail(tr("Пароль не изменён: данные пользователя уже изменились, повторите попытку"));
        return;
    }
    self->clearSecrets();
    self->setBusy(false);
    self->setError(QString());
    emit self->passwordChanged();
}

// Фабрика для меню: systemval.menu.func_name = 'ChangePassword'
MODULE_EXPORT void *ChangePassword(Context ctx)
{
    return static_cast<void *>(new ChangePasswordBackend(ctx));
}
