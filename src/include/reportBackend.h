#ifndef REPORTBACKEND_H
#define REPORTBACKEND_H

#include <QObject>
#include <QString>
#include <QStringList>
#include <QUrl>
#include <QDir>
#include <QFileInfo>
#include <QStandardPaths>
#include <QDateTime>
#include <QRegularExpression>
#include <QAbstractItemModel>
#include <memory>
#include "moduleAPI.h"
#include "defenitions.h"
#include "sqlGuard.h"
#include "tableModel.h"
#include "officeExport.h"

// Описание отчёта: всё, чем один отчёт отличается от другого
struct ReportInfo {
    QString title;            // заголовок в документе, имя листа
    QString defaultSql;       // запрос, который строит таблицу по умолчанию
    QString defaultFileName;  // имя файла по умолчанию (без расширения)
    QStringList columns;      // порядок столбцов запроса по умолчанию
};

// Контракт и готовая реализация для модулей-отчётов (только чтение + выгрузка).
// Модуль-отчёт возвращает `new IReportBackend(ctx, {...})`; если нужна своя логика,
// наследуется и переопределяет loadData()
class ReportBackend : public QObject {
    Q_OBJECT
    Q_PROPERTY(QAbstractItemModel *model READ model CONSTANT)
    Q_PROPERTY(bool canSelect READ canSelect CONSTANT)
    Q_PROPERTY(QString title READ title CONSTANT)
    Q_PROPERTY(QString defaultFileName READ defaultFileName CONSTANT)
    Q_PROPERTY(QString defaultExportDir READ defaultExportDir CONSTANT)
    Q_PROPERTY(QString lastError READ lastError NOTIFY statusChanged)
    Q_PROPERTY(QString lastInfo READ lastInfo NOTIFY statusChanged)

public:
    ReportBackend(Context ctx, ReportInfo info)
        : m_context(ctx), m_info(std::move(info)),
          m_model(std::make_unique<TableModel>()) {}

    Context &getContext() { return m_context; }
    QAbstractItemModel *model() const { return m_model.get(); }
    bool canSelect() const { return (m_context.userRights & 1) != 0; }
    QString title() const { return m_info.title; }
    QString defaultFileName() const { return m_info.defaultFileName; }
    // Папка «Документы» текущего пользователя
    QString defaultExportDir() const {
        return QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation);
    }
    QString lastError() const { return m_lastError; }
    QString lastInfo() const { return m_lastInfo; }

    // Пустой sql - запрос отчёта по умолчанию, иначе пользовательский SELECT
    Q_INVOKABLE virtual void loadData(const QString &sql = QString()) {
        if (!canSelect()) {
            setError(QStringLiteral("Недостаточно прав для чтения"));
            return;
        }
        const bool isDefault = sql.trimmed().isEmpty();
        m_lastWasDefault = isDefault;
        const QByteArray utf8 = (isDefault ? m_info.defaultSql : sql).toUtf8();
        QVariantMap params;
        const int id = m_context.executeQuery(this, utf8.constData(), &params,
                                              &ReportBackend::selectCallback, MAINSCHEMA);
        if (id == -1)
            setError(QStringLiteral("Не удалось отправить запрос"));
    }

    // Пользовательский запрос. В отчётах допустим только SELECT (право R)
    Q_INVOKABLE void executeUserQuery(const QString &sql) {
        const QString text = sql.trimmed();
        if (text.isEmpty()) {
            setError(QStringLiteral("Запрос пуст"));
            return;
        }
        if (SqlGuard::hasMultipleStatements(text)) {
            setError(QStringLiteral("Допускается только один запрос за раз"));
            return;
        }
        if (SqlGuard::detectQueryType(text) != SqlGuard::QueryType::Select) {
            setError(QStringLiteral("В отчётах допустим только SELECT"));
            return;
        }
        loadData(text);
    }

    // Выгрузка того, что сейчас показано в таблице. Возвращает true при успехе;
    // результат (путь к файлу или причина отказа) приходит через lastInfo / lastError
    Q_INVOKABLE bool exportToWord(const QString &dir, const QString &fileName) {
        return exportTable(dir, fileName, QStringLiteral(".docx"));
    }
    Q_INVOKABLE bool exportToExcel(const QString &dir, const QString &fileName) {
        return exportTable(dir, fileName, QStringLiteral(".xlsx"));
    }

    Q_INVOKABLE QString toLocalPath(const QUrl &url) const {
        return QDir::toNativeSeparators(url.toLocalFile());
    }
    Q_INVOKABLE QUrl toUrl(const QString &path) const { return QUrl::fromLocalFile(path); }
    Q_INVOKABLE QString nativePath(const QString &path) const {
        return QDir::toNativeSeparators(path);
    }
    Q_INVOKABLE void clearStatus() { setStatus(QString(), QString()); }

    void setError(const QString &error) { setStatus(error, QString()); }
    void setInfo(const QString &info) { setStatus(QString(), info); }

signals:
    void statusChanged();

private:
    void setStatus(const QString &error, const QString &info) {
        if (m_lastError == error && m_lastInfo == info)
            return;
        m_lastError = error;
        m_lastInfo = info;
        emit statusChanged();
    }

    bool exportTable(const QString &dir, const QString &fileName, const QString &ext) {
        if (!canSelect()) {
            setError(QStringLiteral("Недостаточно прав для выгрузки"));
            return false;
        }
        QAbstractItemModel *m = m_model.get();
        if (m->columnCount() == 0 || m->rowCount() == 0) {
            setError(QStringLiteral("Нет данных для выгрузки"));
            return false;
        }

        QString name = fileName.trimmed();
        if (name.endsWith(ext, Qt::CaseInsensitive))
            name.chop(ext.size());
        if (name.isEmpty()) {
            setError(QStringLiteral("Укажите имя файла"));
            return false;
        }
        static const QRegularExpression forbiddenCharsRegex(QStringLiteral("[\\\\/:*?\"<>|]"));
        if (name.contains(forbiddenCharsRegex)) {
            setError(QStringLiteral("В имени файла нельзя использовать символы \\ / : * ? \" < > |"));
            return false;
        }
        if (dir.trimmed().isEmpty()) {
            setError(QStringLiteral("Выберите папку для сохранения"));
            return false;
        }
        QDir target(dir);
        if (!target.exists() && !target.mkpath(QStringLiteral("."))) {
            setError(QStringLiteral("Не удалось создать папку: ") + QDir::toNativeSeparators(dir));
            return false;
        }

        QStringList headers;
        for (int c = 0; c < m->columnCount(); ++c)
            headers << m->headerData(c, Qt::Horizontal, Qt::DisplayRole).toString();
        QList<QVariantList> rows;
        for (int r = 0; r < m->rowCount(); ++r) {
            QVariantList row;
            for (int c = 0; c < m->columnCount(); ++c)
                row << m->data(m->index(r, c), Qt::DisplayRole);
            rows.append(row);
        }

        const QString path = target.filePath(name + ext);
        const QString error = ext == QStringLiteral(".docx")
            ? OfficeExport::writeDocx(path, m_info.title, headers, rows)
            : OfficeExport::writeXlsx(path, m_info.title, headers, rows);
        if (!error.isEmpty()) {
            setError(error);
            return false;
        }
        setInfo(QStringLiteral("Сохранено: ") + QDir::toNativeSeparators(path));
        return true;
    }

    static void selectCallback(void *user, int, const QVariantList &rows, const char *error) {
        ReportBackend *self = static_cast<ReportBackend *>(user);
        if (error) {
            self->setError(QString::fromUtf8(error));
            return;
        }
        // порядок столбцов задан только для запроса по умолчанию
        self->m_model->setColumnOrder(self->m_lastWasDefault ? self->m_info.columns : QStringList());
        self->m_model->setData(rows);
        self->clearStatus(); // в поле ответа снова «OK»
    }

    Context m_context;
    ReportInfo m_info;
    std::unique_ptr<TableModel> m_model;
    QString m_lastError;
    QString m_lastInfo;
    bool m_lastWasDefault = true;
};

#endif // REPORTBACKEND_H
