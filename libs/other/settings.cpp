#include <QDateTime>
#include <QRandomGenerator>
#include <QMessageAuthenticationCode>
#include <QCryptographicHash>
#include <QSettings>
#include <QStandardPaths>
#include <QDir>
#include <QUrl>
#include <QSet>
#include <QStringList>
#include "settingsBackend.h"
#include "defenitions.h"

// moduleApiVersion() уже экспортируется из changePassword.cpp — один на MAIN.dll.

namespace {

QByteArray randomBytes(int n)
{
    QByteArray out(n, '\0');
    int i = 0;
    while (i < n) {
        quint64 v = QRandomGenerator::system()->generate64();
        for (int j = 0; j < 8 && i < n; ++j, ++i) {
            out[i] = char(v & 0xFF);
            v >>= 8;
        }
    }
    return out;
}

// Реестр живых бэкендов: страховка от колбэка в удалённый объект,
// если страницу закрыли, пока запрос ещё в работе.
QSet<SettingsBackend *> g_alive;

// key из QML -> колонка в systemval.user_settings (белый список идентификаторов).
const QHash<QString, QString> kColumns = {
    { QStringLiteral("theme"),         QStringLiteral("theme") },
    { QStringLiteral("fontSize"),      QStringLiteral("font_size") },
    { QStringLiteral("language"),      QStringLiteral("language") },
    { QStringLiteral("confirmDelete"), QStringLiteral("confirm_delete") },
    { QStringLiteral("autoLockMin"),   QStringLiteral("auto_lock_min") },
    { QStringLiteral("exportDir"),     QStringLiteral("export_dir") },
    };

// ---------- TOTP (RFC 6238 / RFC 4226), совместимо с Google Authenticator ----------

QString base32Encode(const QByteArray &data)
{
    static const char alphabet[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";
    QString out;
    quint32 buffer = 0;
    int bits = 0;
    for (unsigned char c : data) {
        buffer = (buffer << 8) | c;
        bits += 8;
        while (bits >= 5) {
            bits -= 5;
            out += QLatin1Char(alphabet[(buffer >> bits) & 31]);
        }
    }
    if (bits > 0)
        out += QLatin1Char(alphabet[(buffer << (5 - bits)) & 31]);
    return out; // 20 байт = 160 бит -> ровно 32 символа, без '='
}

QByteArray base32Decode(const QString &s)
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

QString totpCode(const QByteArray &key, quint64 timeSec, quint64 period = 30)
{
    quint64 counter = timeSec / period;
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

bool verifyTotp(const QString &secretBase32, const QString &code)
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

// ---------- Шифрование секрета для колонки user_2fa.encrypted_secret ----------
// Формат: v1:<saltB64>:<cipherB64>:<tagB64>
// Поток: pad = HMAC-SHA256(encKey, salt || counterBE32), cipher = plain XOR pad.
// Целостность: tag = HMAC-SHA256(macKey, salt || cipher), encrypt-then-MAC.
// Ключи: HMAC-SHA256(pepper, "enc"/"mac" || salt) — pepper высокоэнтропийный,
// поэтому быстрый KDF здесь корректен (Argon2 нужен только для паролей).
// Честное замечание: pepper вшит в DLL — это защита от чтения дампа БД,
// а не от реверса модуля. Когда Authorization начнёт проверять коды при
// восстановлении пароля, вынесем эти функции в src/include/totpSecret.h.

const QByteArray kPepper =
    QByteArrayLiteral("Gai2fa-static-pepper-8f4c1a9e7b3d6052");

QByteArray deriveKey(const QByteArray &salt, const char *purpose)
{
    return QMessageAuthenticationCode::hash(QByteArray(purpose) + salt, kPepper,
                                            QCryptographicHash::Sha256);
}

QByteArray xorStream(const QByteArray &data, const QByteArray &key, const QByteArray &salt)
{
    QByteArray out(data.size(), '\0');
    for (int off = 0; off < data.size(); off += 32) {
        const quint32 block = quint32(off / 32);
        QByteArray ctr(4, '\0');
        ctr[0] = char((block >> 24) & 0xFF);
        ctr[1] = char((block >> 16) & 0xFF);
        ctr[2] = char((block >> 8)  & 0xFF);
        ctr[3] = char(block & 0xFF);
        const QByteArray pad =
            QMessageAuthenticationCode::hash(salt + ctr, key, QCryptographicHash::Sha256);
        const int n = qMin(32, data.size() - off);
        for (int i = 0; i < n; ++i)
            out[off + i] = char(data.at(off + i) ^ pad.at(i));
    }
    return out;
}

QString encryptSecret(const QString &plain)
{
    const QByteArray salt = randomBytes(16);

    const QByteArray cipher = xorStream(plain.toUtf8(), deriveKey(salt, "enc"), salt);
    const QByteArray tag = QMessageAuthenticationCode::hash(
        salt + cipher, deriveKey(salt, "mac"), QCryptographicHash::Sha256);

    return QStringLiteral("v1:") + QString::fromLatin1(salt.toBase64()) + ':'
           + QString::fromLatin1(cipher.toBase64()) + ':'
           + QString::fromLatin1(tag.toBase64());
}

QString decryptSecret(const QString &stored)
{
    const QStringList parts = stored.split(':');
    if (parts.size() != 4 || parts[0] != QLatin1String("v1")) return QString();

    const QByteArray salt   = QByteArray::fromBase64(parts[1].toLatin1());
    const QByteArray cipher = QByteArray::fromBase64(parts[2].toLatin1());
    const QByteArray tag    = QByteArray::fromBase64(parts[3].toLatin1());
    if (salt.isEmpty() || cipher.isEmpty()) return QString();

    const QByteArray expect = QMessageAuthenticationCode::hash(
        salt + cipher, deriveKey(salt, "mac"), QCryptographicHash::Sha256);
    if (tag != expect) return QString(); // повреждено или подменено

    return QString::fromUtf8(xorStream(cipher, deriveKey(salt, "enc"), salt));
}

QVariant orDefault(const QVariant &v, const QVariant &def)
{
    return (v.isValid() && !v.isNull()) ? v : def;
}

} // namespace

// ---------- жизненный цикл ----------

SettingsBackend::SettingsBackend(Context ctx)
    : m_ctx(ctx)
{
    g_alive.insert(this);
}

SettingsBackend::~SettingsBackend()
{
    g_alive.remove(this);
}

void SettingsBackend::setError(const QString &error)
{
    if (m_error == error) return;
    m_error = error;
    emit errorTextChanged();
}

void SettingsBackend::addBusy(int delta)
{
    const bool was = m_busy > 0;
    m_busy += delta;
    if (was != (m_busy > 0))
        emit busyChanged();
}

QVariantList SettingsBackend::themes() const
{
    return {
             QVariantMap{ { "id", "dark" },     { "title", QString::fromUtf8("Тёмная (по умолчанию)") } },
             QVariantMap{ { "id", "light" },    { "title", QString::fromUtf8("Светлая") } },
             QVariantMap{ { "id", "contrast" }, { "title", QString::fromUtf8("Высокая контрастность") } },
             };
}

QVariantList SettingsBackend::languages() const
{
    return {
             QVariantMap{ { "id", "ru" }, { "title", QString::fromUtf8("Русский") } },
             QVariantMap{ { "id", "en" }, { "title", QStringLiteral("English") } },
             };
}

QString SettingsBackend::totpUri() const
{
    if (m_pendingSecret.isEmpty()) return QString();
    const QString issuer = QString::fromUtf8("АИС ГАИ");
    return QStringLiteral("otpauth://totp/")
           + QString::fromUtf8(QUrl::toPercentEncoding(issuer + ":" + m_login))
           + QStringLiteral("?secret=") + m_pendingSecret
           + QStringLiteral("&issuer=") + QString::fromUtf8(QUrl::toPercentEncoding(issuer))
           + QStringLiteral("&algorithm=SHA1&digits=6&period=30");
}

// ---------- транспорт запросов (паттерн changePassword.cpp) ----------

void SettingsBackend::sendQuery(const QString &sql, const QVariantMap &params,
                                const QString &key, const QVariant &value)
{
    addBusy(+1);
    const QByteArray sqlUtf8 = sql.toUtf8();
    const int id = m_ctx.executeQuery(this, sqlUtf8.constData(), &params,
                                      &SettingsBackend::queryCallback, SYSTEMSHEMA);
    if (id == -1) {
        addBusy(-1);
        setError(QStringLiteral("Не удалось отправить запрос"));
        return;
    }
    m_pending.insert(id, Pending{ key, value });
}

void SettingsBackend::queryCallback(void *user, int requestId,
                                    const QVariantList &rows, const char *error)
{
    auto *self = static_cast<SettingsBackend *>(user);
    if (!self || !g_alive.contains(self)) return;
    self->handleResult(requestId, rows, error ? QString::fromUtf8(error) : QString());
}

void SettingsBackend::handleResult(int requestId, const QVariantList &rows,
                                   const QString &error)
{
    const auto it = m_pending.find(requestId);
    if (it == m_pending.end()) return;
    const Pending p = it.value();
    m_pending.erase(it);
    addBusy(-1);

    if (!error.isEmpty()) {
        setError(error);
        return;
    }

    if (p.key == QLatin1String("__load")) {
        if (rows.isEmpty()) {
            setError(QStringLiteral("Пользователь не найден"));
            return;
        }
        applyLoaded(rows.first().toMap());
        emit loaded();
        return;
    }

    if (p.key == QLatin1String("__totpEnable")) {
        if (rows.isEmpty()) {
            setError(QStringLiteral("Ключ 2FA не сохранён"));
            return;
        }
        m_totpSecret = m_pendingSecret; // busy-о guard гарантирует, что он не перезаписан
        m_pendingSecret.clear();
        m_totpEnabled = true;
        emit totpSetupChanged();
        emit totpEnabledChanged();
        emit settingSaved(QStringLiteral("totpEnabled"), true);
        return;
    }
    if (p.key == QLatin1String("__totpDisable")) {
        if (rows.isEmpty()) {
            setError(QStringLiteral("2FA не настроена или уже отключена"));
            return;
        }
        m_totpSecret.clear();
        m_totpEnabled = false;
        emit totpEnabledChanged();
        emit settingSaved(QStringLiteral("totpEnabled"), false);
        return;
    }

    applyValue(p.key, p.value);
    persistLocal(p.key, p.value);
    emit settingSaved(p.key, p.value);
}

// ---------- загрузка / применение ----------

void SettingsBackend::load(const QString &login)
{
    if (login.trimmed().isEmpty()) {
        setError(QStringLiteral("Не удалось определить текущего пользователя"));
        return;
    }
    m_login = login;
    m_userId = 0;
    setError(QString());

    QVariantMap params;
    params.insert(QStringLiteral(":login"), m_login);
    // LATERAL: последний ключ пользователя (в user_2fa нет UNIQUE по user_id)
    sendQuery(QStringLiteral(
                  "SELECT u.user_id, s.theme, s.font_size, s.language, s.confirm_delete, "
                  "       s.auto_lock_min, s.export_dir, f.encrypted_secret, f.is_enabled "
                  "FROM systemval.users u "
                  "LEFT JOIN systemval.user_settings s ON s.user_id = u.user_id "
                  "LEFT JOIN LATERAL ("
                  "    SELECT encrypted_secret, is_enabled FROM systemval.user_2fa "
                  "    WHERE user_id = u.user_id ORDER BY created_at DESC LIMIT 1"
                  ") f ON true "
                  "WHERE u.username = :login"),
              params, QStringLiteral("__load"));
}

void SettingsBackend::applyLoaded(const QVariantMap &row)
{
    m_userId        = row.value("user_id").toInt();
    m_theme         = orDefault(row.value("theme"),          QStringLiteral("dark")).toString();
    m_fontSize      = orDefault(row.value("font_size"),      14).toInt();
    m_language      = orDefault(row.value("language"),       QStringLiteral("ru")).toString();
    m_confirmDelete = orDefault(row.value("confirm_delete"), true).toBool();
    m_autoLockMin   = orDefault(row.value("auto_lock_min"),  0).toInt();
    m_exportDir     = orDefault(row.value("export_dir"),     QString()).toString();

    m_totpEnabled = orDefault(row.value("is_enabled"), false).toBool();
    const QString encrypted = orDefault(row.value("encrypted_secret"), QString()).toString();
    m_totpSecret  = encrypted.isEmpty() ? QString() : decryptSecret(encrypted);
    if (m_totpEnabled && m_totpSecret.isEmpty()) {
        m_totpEnabled = false;
        setError(QStringLiteral("Ключ 2FA повреждён — настройте 2FA заново"));
    }

    // Зеркало в тот же settings.ini, что читает AppSettings (без секретов!)
    persistLocal(QStringLiteral("theme"),         m_theme);
    persistLocal(QStringLiteral("fontSize"),      m_fontSize);
    persistLocal(QStringLiteral("language"),      m_language);
    persistLocal(QStringLiteral("confirmDelete"), m_confirmDelete);
    persistLocal(QStringLiteral("autoLockMin"),   m_autoLockMin);
    persistLocal(QStringLiteral("exportDir"),     m_exportDir);

    emit themeChanged();
    emit fontSizeChanged();
    emit languageChanged();
    emit confirmDeleteChanged();
    emit autoLockMinChanged();
    emit exportDirChanged();
    emit totpEnabledChanged();
}

void SettingsBackend::applyValue(const QString &key, const QVariant &value)
{
    if      (key == QLatin1String("theme"))         { m_theme = value.toString();       emit themeChanged(); }
    else if (key == QLatin1String("fontSize"))      { m_fontSize = value.toInt();       emit fontSizeChanged(); }
    else if (key == QLatin1String("language"))      { m_language = value.toString();    emit languageChanged(); }
    else if (key == QLatin1String("confirmDelete")) { m_confirmDelete = value.toBool(); emit confirmDeleteChanged(); }
    else if (key == QLatin1String("autoLockMin"))   { m_autoLockMin = value.toInt();    emit autoLockMinChanged(); }
    else if (key == QLatin1String("exportDir"))     { m_exportDir = value.toString();   emit exportDirChanged(); }
}

// Тот же settings.ini, что у AppSettings: exe и DLL — один процесс,
// AppConfigLocation совпадает. AppSettings::save() пишет только server/ и ui/.
void SettingsBackend::persistLocal(const QString &key, const QVariant &value)
{
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::AppConfigLocation);
    QDir().mkpath(dir);
    QSettings s(dir + QStringLiteral("/settings.ini"), QSettings::IniFormat);
    s.setValue(QStringLiteral("user/") + key, value);
}

// ---------- сохранение настроек ----------

bool SettingsBackend::validate(const QString &key, const QVariant &value,
                               QVariant &normalized, QString &error) const
{
    if (!kColumns.contains(key)) {
        error = QStringLiteral("Неизвестный параметр: ") + key;
        return false;
    }
    if (key == QLatin1String("theme")) {
        const QString v = value.toString();
        for (const QVariant &t : themes())
            if (t.toMap().value("id").toString() == v) { normalized = v; return true; }
        error = QStringLiteral("Неизвестная тема: ") + v;
        return false;
    }
    if (key == QLatin1String("language")) {
        const QString v = value.toString();
        for (const QVariant &l : languages())
            if (l.toMap().value("id").toString() == v) { normalized = v; return true; }
        error = QStringLiteral("Неизвестный язык: ") + v;
        return false;
    }
    if (key == QLatin1String("fontSize")) {
        bool ok = false;
        const int v = value.toInt(&ok);
        if (!ok || v < 10 || v > 22) {
            error = QStringLiteral("Размер шрифта должен быть от 10 до 22");
            return false;
        }
        normalized = v;
        return true;
    }
    if (key == QLatin1String("autoLockMin")) {
        bool ok = false;
        const int v = value.toInt(&ok);
        if (!ok || v < 0 || v > 120) {
            error = QStringLiteral("Автоблокировка: от 0 до 120 минут (0 — выключено)");
            return false;
        }
        normalized = v;
        return true;
    }
    if (key == QLatin1String("confirmDelete")) {
        normalized = value.toBool();
        return true;
    }
    const QString v = value.toString().trimmed(); // exportDir
    if (v.size() > 500) {
        error = QStringLiteral("Слишком длинный путь");
        return false;
    }
    normalized = v;
    return true;
}

void SettingsBackend::save(const QString &key, const QVariant &value)
{
    if (!canEdit()) {
        setError(QStringLiteral("Недостаточно прав для изменения настроек"));
        return;
    }
    if (m_userId <= 0) {
        setError(QStringLiteral("Настройки ещё не загружены"));
        return;
    }
    QVariant normalized;
    QString error;
    if (!validate(key, value, normalized, error)) {
        setError(error);
        return;
    }
    setError(QString());

    const QString col = kColumns.value(key); // только из белого списка
    QVariantMap params;
    params.insert(QStringLiteral(":uid"), m_userId);
    params.insert(QStringLiteral(":value"), normalized);
    sendQuery(QStringLiteral(
                  "INSERT INTO systemval.user_settings (user_id, %1) VALUES (:uid, :value) "
                  "ON CONFLICT (user_id) DO UPDATE SET %1 = EXCLUDED.%1").arg(col),
              params, key, normalized);
}

// ---------- 2FA ----------

void SettingsBackend::beginTotpSetup()
{
    if (!canEdit()) {
        setError(QStringLiteral("Недостаточно прав для изменения настроек"));
        return;
    }
    if (m_userId <= 0) {
        setError(QStringLiteral("Настройки ещё не загружены"));
        return;
    }
    if (busy()) {
        setError(QStringLiteral("Дождитесь завершения текущей операции"));
        return;
    }
    m_pendingSecret = base32Encode(randomBytes(20));
    setError(QString());
    emit totpSetupChanged();
}

void SettingsBackend::cancelTotpSetup()
{
    if (m_pendingSecret.isEmpty()) return;
    m_pendingSecret.clear();
    emit totpSetupChanged();
}

void SettingsBackend::confirmTotpSetup(const QString &code)
{
    if (!canEdit()) {
        setError(QStringLiteral("Недостаточно прав для изменения настроек"));
        return;
    }
    if (m_pendingSecret.isEmpty()) {
        setError(QStringLiteral("Сначала нажмите «Настроить 2FA»"));
        return;
    }
    if (busy()) {
        setError(QStringLiteral("Дождитесь завершения текущей операции"));
        return;
    }
    if (!verifyTotp(m_pendingSecret, code)) {
        setError(QStringLiteral("Код не подходит. Проверьте, что время на телефоне "
                                "синхронизировано, и попробуйте следующий код"));
        return;
    }
    setError(QString());

    // В БД — только шифрованный секрет, и только после подтверждения кодом.
    // В user_2fa нет UNIQUE(user_id), поэтому замена ключа — атомарный CTE.
    QVariantMap params;
    params.insert(QStringLiteral(":uid"), m_userId);
    params.insert(QStringLiteral(":secret"), encryptSecret(m_pendingSecret));
    sendQuery(QStringLiteral(
                  "WITH removed AS ("
                  "    DELETE FROM systemval.user_2fa WHERE user_id = :uid"
                  ") "
                  "INSERT INTO systemval.user_2fa (user_id, encrypted_secret, is_enabled) "
                  "VALUES (:uid, :secret, true) RETURNING user_id"),
              params, QStringLiteral("__totpEnable"));
}

void SettingsBackend::disableTotp(const QString &code)
{
    if (!canEdit()) {
        setError(QStringLiteral("Недостаточно прав для изменения настроек"));
        return;
    }
    if (!m_totpEnabled || m_totpSecret.isEmpty()) {
        setError(QStringLiteral("2FA не настроена"));
        return;
    }
    if (busy()) {
        setError(QStringLiteral("Дождитесь завершения текущей операции"));
        return;
    }
    if (!verifyTotp(m_totpSecret, code)) {
        setError(QStringLiteral("Неверный код из приложения"));
        return;
    }
    setError(QString());

    QVariantMap params;
    params.insert(QStringLiteral(":uid"), m_userId);
    sendQuery(QStringLiteral(
                  "UPDATE systemval.user_2fa SET is_enabled = false "
                  "WHERE user_id = :uid AND is_enabled RETURNING user_id"),
              params, QStringLiteral("__totpDisable"));
}

// Фабрика для меню: systemval.menu.func_name = 'Settings', dll_name = 'MAIN'
MODULE_EXPORT void *Settings(Context ctx)
{
    return static_cast<void *>(new SettingsBackend(ctx));
}