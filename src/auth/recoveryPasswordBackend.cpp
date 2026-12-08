#include "recoveryPasswordBackend.h"
#include "authorization.h"
#include "hexByArgon2.h"
#include <QDateTime>
#include <QMessageAuthenticationCode>
#include <QCryptographicHash>
#include <QJSEngine>

RecoveryPasswordBackend::RecoveryPasswordBackend(QObject *parent)
    : QObject(parent)
{
    // Подписываемся на сигналы Authorization для обработки ответов БД
    connect(&Authorization::instance(), &Authorization::queryFinished,
            this, &RecoveryPasswordBackend::onQueryFinished);
    connect(&Authorization::instance(), &Authorization::queryError,
            this, &RecoveryPasswordBackend::onQueryError);
}

RecoveryPasswordBackend& RecoveryPasswordBackend::instance()
{
    static RecoveryPasswordBackend inst;
    return inst;
}

RecoveryPasswordBackend* RecoveryPasswordBackend::create(QQmlEngine *, QJSEngine *)
{
    QJSEngine::setObjectOwnership(&instance(), QJSEngine::CppOwnership);
    return &instance();
}

void RecoveryPasswordBackend::setError(const QString &e)
{
    if (m_error == e) return;
    m_error = e;
    emit errorTextChanged();
}

void RecoveryPasswordBackend::setBusy(bool b)
{
    if (m_busy == b) return;
    m_busy = b;
    emit busyChanged();
}

void RecoveryPasswordBackend::setStep(int s)
{
    if (m_step == s) return;
    m_step = s;
    emit stepChanged();
}

void RecoveryPasswordBackend::reset()
{
    m_login.clear();
    m_totpSecret.clear();
    m_userId = 0;
    m_startRequestId = -1;
    m_updateRequestId = -1;
    setError(QString());
    setStep(0);
}

// Шаг 1: запрашиваем пользователя и его 2FA-секрет через Authorization
void RecoveryPasswordBackend::startRecovery(const QString &login)
{
    if (m_busy) return;
    const QString trimmed = login.trimmed();
    if (trimmed.isEmpty()) {
        setError(QStringLiteral("Введите логин"));
        return;
    }

    setBusy(true);
    setError(QString());
    m_login = trimmed;

    QVariantMap params;
    params.insert(QStringLiteral(":login"), m_login);

    m_startRequestId = Authorization::instance().executeQueryAsync(
        QStringLiteral(
            "SELECT u.user_id, f.encrypted_secret, f.is_enabled "
            "FROM systemval.users u "
            "LEFT JOIN LATERAL ("
            "    SELECT encrypted_secret, is_enabled FROM systemval.user_2fa "
            "    WHERE user_id = u.user_id ORDER BY created_at DESC LIMIT 1"
            ") f ON true "
            "WHERE u.username = :login"),
        params);

    if (m_startRequestId == -1) {
        setBusy(false);
        setError(QStringLiteral("Не удалось отправить запрос"));
    }
}

// Обработка ответа на startRecovery
void RecoveryPasswordBackend::onQueryFinished(int requestId, const QVariantList &data)
{
    if (requestId != m_startRequestId && requestId != m_updateRequestId) return;

    if (requestId == m_startRequestId) {
        if (data.isEmpty()) {
            setBusy(false);
            setError(QStringLiteral("Пользователь не найден или 2FA не настроена"));
            return;
        }

        const QVariantMap row = data.first().toMap();
        m_userId = row.value(QStringLiteral("user_id")).toInt();
        const QString encrypted = row.value(QStringLiteral("encrypted_secret")).toString();
        const bool enabled = row.value(QStringLiteral("is_enabled")).toBool();

        if (!enabled || encrypted.isEmpty()) {
            setBusy(false);
            setError(QStringLiteral("У этого пользователя не настроена двухфакторная аутентификация"));
            return;
        }

        // TODO: если секрет зашифрован — расшифровать через decryptSecret()
        // Пока считаем, что хранится в открытом виде (base32).
        m_totpSecret = encrypted;
        setBusy(false);
        setStep(1);
    }
    else if (requestId == m_updateRequestId) {
        // UPDATE пароля завершён
        if (data.isEmpty()) {
            setBusy(false);
            setError(QStringLiteral("Пароль не изменён: пользователь не найден"));
            return;
        }
        setBusy(false);
        setStep(3);  // успех
    }
}

void RecoveryPasswordBackend::onQueryError(int requestId, const QString &error)
{
    if (requestId != m_startRequestId && requestId != m_updateRequestId) return;
    setBusy(false);
    setError(error);
}

// Шаг 2: локальная проверка TOTP (без БД)
void RecoveryPasswordBackend::verifyCode(const QString &code)
{
    if (m_busy) return;
    if (m_step != 1) {
        setError(QStringLiteral("Сначала введите логин"));
        return;
    }
    if (code.trimmed().length() != 6) {
        setError(QStringLiteral("Код должен содержать 6 цифр"));
        return;
    }

    setBusy(true);
    setError(QString());

    if (!verifyTotp(m_totpSecret, code)) {
        setBusy(false);
        setError(QStringLiteral("Неверный код. Проверьте время на телефоне и попробуйте следующий"));
        return;
    }

    setBusy(false);
    setStep(2);
}

// Шаг 3: хешируем пароль и обновляем через Authorization
void RecoveryPasswordBackend::setNewPassword(const QString &password)
{
    if (m_busy) return;
    if (m_step != 2) {
        setError(QStringLiteral("Сначала подтвердите код 2FA"));
        return;
    }
    if (password.length() < 6) {
        setError(QStringLiteral("Пароль должен содержать минимум 6 символов"));
        return;
    }

    setBusy(true);
    setError(QString());

    const QString newHash = hashPassword(password);  // из hexByArgon2.h

    QVariantMap params;
    params.insert(QStringLiteral(":new"), newHash);
    params.insert(QStringLiteral(":uid"), m_userId);

    m_updateRequestId = Authorization::instance().executeQueryAsync(
        QStringLiteral("UPDATE systemval.users SET password = :new WHERE user_id = :uid RETURNING user_id"),
        params);

    if (m_updateRequestId == -1) {
        setBusy(false);
        setError(QStringLiteral("Не удалось отправить запрос"));
    }
}

// ---------- TOTP (RFC 6238) — дубликат из settings.cpp, позже вынести в общий заголовок ----------

QByteArray RecoveryPasswordBackend::base32Decode(const QString &s) const
{
    auto value = [](QChar c) -> int {
        const char l = c.toUpper().toLatin1();
        if (l >= 'A' && l <= 'Z') return l - 'A';
        if (l >= '2' && l <= '7') return l - '2' + 26;
        return -1;
    };
    QByteArray out;
    quint32 buffer = 0;
    int bits = 0;
    for (QChar c : s) {
        if (c == QLatin1Char('=')) break;
        const int v = value(c);
        if (v < 0) continue;
        buffer = (buffer << 5) | quint32(v);
        bits += 5;
        if (bits >= 8) {
            bits -= 8;
            out.append(char((buffer >> bits) & 0xFF));
        }
    }
    return out;
}

QString RecoveryPasswordBackend::totpCode(const QByteArray &key, quint64 timeSec) const
{
    quint64 counter = timeSec / 30;
    QByteArray msg(8, '\0');
    for (int i = 7; i >= 0; --i) {
        msg[i] = char(counter & 0xFF);
        counter >>= 8;
    }
    const QByteArray hmac =
        QMessageAuthenticationCode::hash(msg, key, QCryptographicHash::Sha1);
    const int offset = hmac.at(19) & 0x0F;
    const quint32 binary = (quint32(hmac.at(offset)     & 0x7F) << 24)
                           | (quint32(hmac.at(offset + 1) & 0xFF) << 16)
                           | (quint32(hmac.at(offset + 2) & 0xFF) << 8)
                           |  quint32(hmac.at(offset + 3) & 0xFF);
    return QStringLiteral("%1").arg(binary % 1000000, 6, 10, QLatin1Char('0'));
}

bool RecoveryPasswordBackend::verifyTotp(const QString &secretBase32, const QString &code) const
{
    const QString trimmed = code.trimmed();
    if (trimmed.size() != 6) return false;
    for (QChar c : trimmed)
        if (c < QLatin1Char('0') || c > QLatin1Char('9')) return false;

    const QByteArray key = base32Decode(secretBase32);
    if (key.isEmpty()) return false;

    const qint64 now = QDateTime::currentSecsSinceEpoch();
    for (int w = -1; w <= 1; ++w)
        if (totpCode(key, quint64(now + qint64(w) * 30)) == trimmed)
            return true;
    return false;
}