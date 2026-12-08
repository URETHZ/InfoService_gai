#ifndef ICRUDBACKEND_H
#define ICRUDBACKEND_H

#include <QObject>
#include <QString>
#include <QUrl>
#include <QDir>
#include <QStandardPaths>
#include <QRegularExpression>
#include <QAbstractItemModel>
#include "IBackend.h"
#include "officeExport.h"

// контракт для .dll модулей, реализущих работу со справочниками
class ICrudBackend : public IBackend {
    Q_OBJECT
    Q_PROPERTY(QString title READ title CONSTANT)
    Q_PROPERTY(QString defaultFileName READ defaultFileName CONSTANT)
    Q_PROPERTY(QString defaultExportDir READ defaultExportDir CONSTANT)
    Q_PROPERTY(QString lastInfo READ lastInfo NOTIFY infoChanged)
public:
    ICrudBackend(Context ctx) : IBackend(ctx) {}

    // Название справочника: заголовок в документе и имя листа при выгрузке.
    // Наследник переопределяет, чтобы дать своё название
    virtual QString title() const { return QStringLiteral("Справочник"); }
    QString defaultFileName() const { return title(); }
    // Папка «Документы» текущего пользователя
    QString defaultExportDir() const {
        return QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation);
    }
    QString lastInfo() const { return m_lastInfo; }

    // Выгрузка того, что сейчас показано в таблице (как в отчётах). Возвращает true при успехе;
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
    // Сбрасывает ошибку и информационное сообщение (в поле ответа снова «OK»)
    Q_INVOKABLE void clearStatus() {
        clearInfo();
        clearError();
    }

    Q_INVOKABLE virtual bool addRow(const QVariantMap &values) = 0;
    Q_INVOKABLE virtual bool editRow(int row, const QVariantMap &values) = 0;
    Q_INVOKABLE virtual bool removeRow(int row) = 0;

    // INSERT/UPDATE/DELETE выполнен: перезагружаем таблицу запросом по умолчанию
    static void userModifyCallback(void *user, int, const QVariantList &, const char *error) {
        ICrudBackend *self = static_cast<ICrudBackend *>(user);
        if (error)
            self->setError(QString::fromUtf8(error));
        else
            self->loadData(); // при успехе сам сбросит ошибку
    }
    static void selectCallback(void* user, int requestId, const QVariantList &rows, const char* error) {
        ICrudBackend* self = static_cast<ICrudBackend*>(user);
        if (!error) {
            self->setModelData(rows);
            self->clearStatus();
        } else {
            self->setError(error);
        }
    }

    static void modifyCallback(void* user, int requestId, const QVariantList &rows, const char* error) {
        ICrudBackend* self = static_cast<ICrudBackend*>(user);
        if (!error) {
            self->loadData();
        } else {
            self->setError(error);
        }
    }
    void virtual setModelData(const QVariantList &rows) = 0;

signals:
    void infoChanged(); // изменилось информационное сообщение

private:
    void clearInfo() {
        if (m_lastInfo.isEmpty())
            return;
        m_lastInfo.clear();
        emit infoChanged();
    }
    // Одновременно показывается что-то одно: ошибка или сообщение
    void setInfo(const QString &info) {
        clearError();
        if (m_lastInfo == info)
            return;
        m_lastInfo = info;
        emit infoChanged();
    }
    bool failExport(const QString &error) {
        clearInfo();
        setError(error);
        return false;
    }

    bool exportTable(const QString &dir, const QString &fileName, const QString &ext) {
        if (!canSelect())
            return failExport(QStringLiteral("Недостаточно прав для выгрузки"));
        QAbstractItemModel *m = model();
        if (!m || m->columnCount() == 0 || m->rowCount() == 0)
            return failExport(QStringLiteral("Нет данных для выгрузки"));

        QString name = fileName.trimmed();
        if (name.endsWith(ext, Qt::CaseInsensitive))
            name.chop(ext.size());
        if (name.isEmpty())
            return failExport(QStringLiteral("Укажите имя файла"));
        static const QRegularExpression forbiddenCharsRegex(QStringLiteral("[\\\\/:*?\"<>|]"));
        if (name.contains(forbiddenCharsRegex))
            return failExport(QStringLiteral("В имени файла нельзя использовать символы \\ / : * ? \" < > |"));
        if (dir.trimmed().isEmpty())
            return failExport(QStringLiteral("Выберите папку для сохранения"));
        QDir target(dir);
        if (!target.exists() && !target.mkpath(QStringLiteral(".")))
            return failExport(QStringLiteral("Не удалось создать папку: ") + QDir::toNativeSeparators(dir));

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
                                  ? OfficeExport::writeDocx(path, title(), headers, rows)
                                  : OfficeExport::writeXlsx(path, title(), headers, rows);
        if (!error.isEmpty())
            return failExport(error);
        setInfo(QStringLiteral("Сохранено: ") + QDir::toNativeSeparators(path));
        return true;
    }

    QString m_lastInfo;
};
#endif // ICRUDBACKEND_H