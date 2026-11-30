#ifndef TABLEMODEL_DICTIONARY_H
#define TABLEMODEL_DICTIONARY_H

#include <QAbstractTableModel>
#include <QVariantList>
#include <QVariantMap>
#include <QStringList>

class TableModel_Dictionary : public QAbstractTableModel {
    Q_OBJECT
public:
    explicit TableModel_Dictionary(QObject *parent = nullptr) : QAbstractTableModel(parent) {}

    // ОБЯЗАТЕЛЬНЫЕ МЕТОДЫ
    int rowCount(const QModelIndex &parent = QModelIndex()) const override {
        if (parent.isValid()) return 0;
        return m_data.size();
    }

    int columnCount(const QModelIndex &parent = QModelIndex()) const override {
        if (parent.isValid()) return 0;
        return m_headers.size();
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

    // Упрощаем метод data()
    QVariant data(const QModelIndex &index, int role = Qt::DisplayRole) const override {
        if (!index.isValid() || index.row() >= m_data.size()) return QVariant();

        int col = -1;

        // Для DisplayRole берём колонку из index
        if (role == Qt::DisplayRole) {
            col = index.column();
        }
        // Для кастомных ролей (UserRole + 0, UserRole + 1...) используем роль как индекс
        else if (role >= Qt::UserRole) {
            col = role - Qt::UserRole;
        }

        if (col >= 0 && col < m_headers.size()) {
            QString header = m_headers.at(col);
            return m_data.at(index.row()).toMap().value(header);
        }

        return QVariant();
    }

    // Заголовки для отображения в шапке таблицы
    QVariant headerData(int section, Qt::Orientation orientation, int role = Qt::DisplayRole) const override {
        if (role == Qt::DisplayRole && orientation == Qt::Horizontal) {
            return m_headers.at(section);
        }
        return QVariant();
    }

    void setData(const QVariantList &newData) {
        beginResetModel(); // Говорим QML: "Сейчас всё изменится, подожди"

        m_data = newData;
        m_headers.clear();

        // Если данные пришли, берем имена колонок из первого словаря (ключа)
        if (!m_data.isEmpty()) {
            m_headers = m_data.first().toMap().keys();
        }

        endResetModel();   // Говорим QML: "Я закончил, перерисуй таблицу"
    }

private:
    QVariantList m_data;     // Сами данные
    QStringList m_headers;   // Названия колонок
};

#endif // TABLEMODEL_DICTIONARY_H
