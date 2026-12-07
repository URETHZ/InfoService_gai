#ifndef SETTINGSBACKEND_H
#define SETTINGSBACKEND_H

#include <QObject>
#include <QString>
#include <QVariantList>
#include <QVariantMap>
#include <QHash>
#include "moduleAPI.h"

// Раздел «Разное -> Настройки» (MAIN.dll, фабрика Settings).
// Порядок работы: load(login) -> save(key, value) / методы 2FA.
// Хранение: БД (systemval.user_settings, users.totp_*) + зеркало в settings.ini
// AppSettings (группа user/). Фактическое применение темы/шрифта/языка — позже.
// Для записи нужно право E на пункт меню (как в ChangePasswordBackend).
class SettingsBackend : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(QString errorText READ errorText NOTIFY errorTextChanged)
    Q_PROPERTY(bool canEdit READ canEdit CONSTANT)

    // Варианты выбора для интерфейса
    Q_PROPERTY(QVariantList themes    READ themes    CONSTANT)
    Q_PROPERTY(QVariantList languages READ languages CONSTANT)

    // Текущие значения (меняются только после успешной записи в БД)
    Q_PROPERTY(QString theme         READ theme         NOTIFY themeChanged)
    Q_PROPERTY(int     fontSize      READ fontSize      NOTIFY fontSizeChanged)
    Q_PROPERTY(QString language      READ language      NOTIFY languageChanged)
    Q_PROPERTY(bool    confirmDelete READ confirmDelete NOTIFY confirmDeleteChanged)
    Q_PROPERTY(int     autoLockMin   READ autoLockMin   NOTIFY autoLockMinChanged)
    Q_PROPERTY(QString exportDir     READ exportDir     NOTIFY exportDirChanged)

    // 2FA (Google Authenticator, TOTP RFC 6238)
    Q_PROPERTY(bool    totpEnabled READ totpEnabled NOTIFY totpEnabledChanged)
    Q_PROPERTY(QString totpSecret  READ totpSecret  NOTIFY totpSetupChanged) // ожидающий подтверждения, для ручного ввода
    Q_PROPERTY(QString totpUri     READ totpUri     NOTIFY totpSetupChanged) // otpauth:// для QR-кода

public:
    explicit SettingsBackend(Context ctx);
    ~SettingsBackend() override;

    bool busy() const { return m_busy > 0; }
    QString errorText() const { return m_error; }
    bool canEdit() const { return (m_ctx.userRights & 4) != 0; }

    QVariantList themes() const;
    QVariantList languages() const;

    QString theme() const { return m_theme; }
    int fontSize() const { return m_fontSize; }
    QString language() const { return m_language; }
    bool confirmDelete() const { return m_confirmDelete; }
    int autoLockMin() const { return m_autoLockMin; }
    QString exportDir() const { return m_exportDir; }

    bool totpEnabled() const { return m_totpEnabled; }
    QString totpSecret() const { return m_pendingSecret; }
    QString totpUri() const;

    // Загрузить настройки: QML вызывает load(Authorization.currentLogin)
    Q_INVOKABLE void load(const QString &login);

    // Сохранить один параметр.
    // key: "theme" | "fontSize" | "language" | "confirmDelete" | "autoLockMin" | "exportDir"
    Q_INVOKABLE void save(const QString &key, const QVariant &value);

    // 2FA: beginTotpSetup() -> QML показывает QR (totpUri) и секрет ->
    // код из приложения -> confirmTotpSetup(code) -> запись в БД.
    Q_INVOKABLE void beginTotpSetup();
    Q_INVOKABLE void confirmTotpSetup(const QString &code);
    Q_INVOKABLE void cancelTotpSetup();
    Q_INVOKABLE void disableTotp(const QString &code); // отключение тоже по коду

signals:
    void busyChanged();
    void errorTextChanged();
    void themeChanged();
    void fontSizeChanged();
    void languageChanged();
    void confirmDeleteChanged();
    void autoLockMinChanged();
    void exportDirChanged();
    void totpSetupChanged();
    void totpEnabledChanged();

    void loaded();                                                // настройки получены из БД
    void settingSaved(const QString &key, const QVariant &value); // для поля ответа «OK»

private:
    struct Pending { QString key; QVariant value; };

    static void queryCallback(void *user, int requestId,
                              const QVariantList &rows, const char *error);
    void handleResult(int requestId, const QVariantList &rows, const QString &error);

    void applyLoaded(const QVariantMap &row);
    void applyValue(const QString &key, const QVariant &value);
    bool validate(const QString &key, const QVariant &value,
                  QVariant &normalized, QString &error) const;
    void sendQuery(const QString &sql, const QVariantMap &params,
                   const QString &key, const QVariant &value = QVariant());
    void addBusy(int delta);
    void setError(const QString &error);
    static void persistLocal(const QString &key, const QVariant &value);

    Context m_ctx;
    QString m_login;
    int m_userId = 0;              // из users, по нему пишем user_settings
    QHash<int, Pending> m_pending; // requestId -> что сохраняли
    int m_busy = 0;
    QString m_error;

    QString m_theme    = QStringLiteral("dark");
    int     m_fontSize = 14;
    QString m_language = QStringLiteral("ru");
    bool    m_confirmDelete = true;
    int     m_autoLockMin   = 0;
    QString m_exportDir;

    bool    m_totpEnabled = false;
    QString m_totpSecret;    // действующий секрет из БД (в QML и ini не отдаётся)
    QString m_pendingSecret; // сгенерированный, ждёт подтверждения кодом
};

#endif // SETTINGSBACKEND_H