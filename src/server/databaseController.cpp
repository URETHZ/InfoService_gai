#include "databaseController.h"
#include <QSqlDatabase>
#include <QThread>
#include <QRegularExpression>
#include <QTimeZone>
#include <QVariant>


DataBaseController& DataBaseController::instance() {
    static DataBaseController obj;
    return obj;
}

QString DataBaseController::getConnNameByUsername(const QString &user) {
    // Получаем указатель на текущий поток
    QThread *currentThread = QThread::currentThread();

    return QString("%1-%2-%3")
        .arg(m_dbName)
        .arg(user)
        .arg(reinterpret_cast<quintptr>(currentThread));
}

void DataBaseController::addDatabaseName(const QString &user){
    QString name = getConnNameByUsername(user);
    if(!connections.contains(name)){
        connections.insert(name, QSqlDatabase::addDatabase("QPSQL", name));
    }
}

bool DataBaseController::setConnectionParams(const QString &user, const QString &pass, const QString &ip, int port) {
    QString name = getConnNameByUsername(user);
    if(!connections.contains(name)){
        return false;
    }
    connections.value(name).setHostName(ip);
    connections.value(name).setPort(port);
    connections.value(name).setDatabaseName(m_dbName);
    connections.value(name).setUserName(user);
    connections.value(name).setPassword(pass);
    return true;
}

bool DataBaseController::ConnectToDB(const QString &user)
{
    QString name = getConnNameByUsername(user);
    if(!connections.contains(name)){
        return false;
    }
    // Часовой пояс сеанса = часовой пояс этого компьютера. Иначе now()/CURRENT_TIMESTAMP в
    // ограничениях таблиц (например, chk_ДТП_дата: дата не позже текущего момента) считаются по
    // поясу сервера, и время «сейчас», введённое пользователем, оказывается «в будущем»
    QString options = QStringLiteral("connect_timeout=5");
    const QString zone = QString::fromLatin1(QTimeZone::systemTimeZoneId());
    static const QRegularExpression zoneRx(QStringLiteral("^[A-Za-z0-9_+\\-]+(/[A-Za-z0-9_+\\-]+)*$"));
    if (zoneRx.match(zone).hasMatch())
        options += QStringLiteral(" options='-c TimeZone=%1'").arg(zone);
    connections.value(name).setConnectOptions(options);
    return connections.value(name).open();
}

// Универсальный метод для установки соединений
bool DataBaseController::setNamedConnection(const QString &user, const QString &userPswd, const QString &ip, int port) {
    bool opened = DataBaseController::instance().getConnectionByName(user).isOpen(),
         valid = DataBaseController::instance().getConnectionByName(user).isValid();

    if(opened && valid) { return true; }

    DataBaseController::instance().closeConnectionByName(user);

    DataBaseController::instance().addDatabaseName(user);
    DataBaseController::instance().setConnectionParams(user, userPswd, ip, port);
    return DataBaseController::instance().ConnectToDB(user);
}

// Поиск соединения по ключу, если такого нету, возвращает  пустой объект
QSqlDatabase DataBaseController::getConnectionByName(const QString &user) {
    return connections.value(getConnNameByUsername(user), QSqlDatabase());
}

void DataBaseController::closeConnectionByName(const QString &user)
{
    QString name = getConnNameByUsername(user);
    if(connections.contains(name)){
        connections.take(name).close();
        QSqlDatabase::removeDatabase(name);
    }
}
void DataBaseController::closeThreadConnections() {
    QThread *currentThread = QThread::currentThread();
    QString threadIdStr = QString::number(reinterpret_cast<quintptr>(currentThread));

    // Проходим по всем соединениям и ищем те, что принадлежат текущему потоку
    for (const QString &name : connections.keys()) {
        if (name.endsWith(threadIdStr)) {
            connections.value(name).close();
            connections.remove(name);
            QSqlDatabase::removeDatabase(name);
        }
    }
}

// Закрываем соединения
DataBaseController::~DataBaseController() {
    const QStringList names = connections.keys();
    connections.clear();
    for (const QString &name : names) {
        QSqlDatabase::removeDatabase(name);
    }
}