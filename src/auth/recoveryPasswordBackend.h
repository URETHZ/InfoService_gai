#ifndef RECOVERYPASSWORDBACKEND_H
#define RECOVERYPASSWORDBACKEND_H

#include <QObject>
#include <QString>
#include <QtQml/qqmlregistration.h>

class QQmlEngine;

class QJSEngine;

// Восстановление пароля через 2FA (TOTP). Singleton, доступен в QML как RecoveryPassword.
// Все запросы идут через Authorization::executeQueryAsync() (queryManager).
// Сценарий:
//   1. startRecovery(login) — SELECT пользователя и его 2FA-секрета
//   2. verifyCode(code)     — локальная проверка TOTP (без БД)
//   3. setNewPassword(pwd)  — UPDATE пароля с Argon2id-хешем
// После setNewPassword автоматически переходим на шаг 3 (успех).
class RecoveryPasswordBackend : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(QString errorText READ errorText NOTIFY errorTextChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(int step READ step NOTIFY stepChanged)  // 0=login, 1=code, 2=password, 3=done

public:
    static RecoveryPasswordBackend& instance();
    static RecoveryPasswordBackend* create(QQmlEngine *, QJSEngine *);

    QString errorText() const { return m_error; }
    bool busy() const { return m_busy; }
    int step() const { return m_step; }

    Q_INVOKABLE void startRecovery(const QString &login);
    Q_INVOKABLE void verifyCode(const QString &code);
    Q_INVOKABLE void setNewPassword(const QString &password);
    Q_INVOKABLE void reset();

signals:
    void errorTextChanged();
    void busyChanged();
    void stepChanged();

private:
    explicit RecoveryPasswordBackend(QObject *parent = nullptr);

    void setError(const QString &e);
    void setBusy(bool b);
    void setStep(int s);

    // Обработчики сигналов Authorization
    void onQueryFinished(int requestId, const QVariantList &data);
    void onQueryError(int requestId, const QString &error);

    // TOTP (RFC 6238)
    bool verifyTotp(const QString &secretBase32, const QString &code) const;
    QByteArray base32Decode(const QString &s) const;
    QString totpCode(const QByteArray &key, quint64 timeSec) const;

    QString m_login;
    QString m_totpSecret;  // base32, полученный из БД
    int m_userId = 0;
    int m_step = 0;
    bool m_busy = false;
    QString m_error;
    int m_startRequestId = -1;
    int m_updateRequestId = -1;
};

#endif