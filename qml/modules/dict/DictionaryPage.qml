import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Gai

Page {
    property var controller

    Component.onCompleted: {
            if (controller) controller.loadData()
        }

    header: ToolBar {
        RowLayout {
            Button { text: "Добавить"; onClicked: controller.addRow() }
            Button { text: "Удалить"; onClicked: controller.removeRow() }
            Button { text: "Изменить"; onClicked: controller.editRow(1, {}) }
        }
    }
    // Таблица для отображения данных
    TableView {
        anchors.fill: parent
        model: controller.model // Модель данных из C++

        // Колонки можно настраивать, но QSqlTableModel сама подтянет их из БД
        delegate: Rectangle {
            implicitWidth: 150
            implicitHeight: 30
            border.color: "#333"
            //color: "trancparent"
            Text {
                text: display // QML автоматически берет данные из модели
                anchors.centerIn: parent
                color: "blue"
            }
        }
    }
}