#ifndef TABLEMODEL_H
#define TABLEMODEL_H

#include <QAbstractTableModel>
#include <QVariantList>
#include <QVariantMap>
#include <QStringList>

class TableModel : public QAbstractTableModel {
    Q_OBJECT
public:
    explicit TableModel(QObject *parent = nullptr) : QAbstractTableModel(parent) {}

    // ОБЯЗАТЕЛЬНЫЕ МЕТОДЫ
    int rowCount(const QModelIndex &parent = QModelIndex()) const override {
        if (parent.isValid()) return 0;
        return m_data.size();
    }

    int columnCount(const QModelIndex &parent = QModelIndex()) const override {
        if (parent.isValid()) return 0;
        return m_visible.size();   // скрытые столбцы таблицей не показываются
    }

    // Заменяем метод roleNames()
    QHash<int, QByteArray> roleNames() const override {
        QHash<int, QByteArray> roles;

        // ОБЯЗАТЕЛЬНО: добавляем базовую роль DisplayRole
        roles[Qt::DisplayRole] = "display";

        // Кастомные роли для каждой колонки
        for (int i = 0; i < m_headers.size(); ++i) {
            roles[Qt::UserRole + i] = m_headers[i].toUtf8();
        }
        return roles;
    }

    // data(): DisplayRole берёт столбец из index (только видимые), пользовательские роли
    // (UserRole + n) дают доступ к любому столбцу по имени, в том числе скрытому
    QVariant data(const QModelIndex &index, int role = Qt::DisplayRole) const override {
        if (!index.isValid() || index.row() >= m_data.size()) return QVariant();

        QString header;
        if (role == Qt::DisplayRole) {
            if (index.column() < 0 || index.column() >= m_visible.size()) return QVariant();
            header = m_visible.at(index.column());
        } else if (role >= Qt::UserRole) {
            const int col = role - Qt::UserRole;
            if (col < 0 || col >= m_headers.size()) return QVariant();
            header = m_headers.at(col);
        } else {
            return QVariant();
        }
        return m_data.at(index.row()).toMap().value(header);
    }

    // Заголовки для отображения в шапке таблицы (только видимые столбцы)
    QVariant headerData(int section, Qt::Orientation orientation, int role = Qt::DisplayRole) const override {
        if (role == Qt::DisplayRole && orientation == Qt::Horizontal
            && section >= 0 && section < m_visible.size()) {
            return m_visible.at(section);
        }
        return QVariant();
    }

    // Значение ячейки по имени столбца - работает и для скрытых столбцов (например, id внешних ключей)
    Q_INVOKABLE QVariant value(int row, const QString &column) const {
        if (row < 0 || row >= m_data.size()) return QVariant();
        return m_data.at(row).toMap().value(column);
    }

    void setData(const QVariantList &newData) {
        beginResetModel(); // Говорим QML: "Сейчас всё изменится, подожди"

        m_data = newData;
        m_headers.clear();

        // Если данные пришли, берем имена колонок из первого словаря (ключа)
        if (!m_data.isEmpty()) {
            const QStringList keys = m_data.first().toMap().keys(); // QVariantMap: по алфавиту
            // Заданный порядок столбцов: сначала они, остальные следом
            for (const QString &name : m_order)
                if (keys.contains(name))
                    m_headers.append(name);
            for (const QString &name : keys)
                if (!m_headers.contains(name))
                    m_headers.append(name);
        }

        m_visible.clear();
        for (const QString &name : std::as_const(m_headers))
            if (!m_hidden.contains(name))
                m_visible.append(name);


        endResetModel();   // Говорим QML: "Я закончил, перерисуй таблицу"
    }

    // Порядок столбцов (QVariantMap его не хранит). Действует со следующего setData();
    // пустой список - столбцы по алфавиту
    void setColumnOrder(const QStringList &order) { m_order = order; }

    // Скрытые столбцы: данные остаются в модели (value(), роли), но в таблице не видны.
    // Действует со следующего setData()
    void setHiddenColumns(const QStringList &hidden) { m_hidden = hidden; }

private:
    QStringList m_order;
    QStringList m_hidden;    // имена скрытых столбцов
    QStringList m_visible;   // m_headers без скрытых - то, что видит таблица
    QVariantList m_data;     // Сами данные
    QStringList m_headers;   // Названия колонок
};

#endif // TABLEMODEL_H
