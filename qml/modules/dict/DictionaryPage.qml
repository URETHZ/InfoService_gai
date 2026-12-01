import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Page {
    id: page
    property var controller

    background: null // прозрачно: виден узор главного окна

    Shortcut {
        sequence: "F5"
        onActivated: if (controller) controller.loadData()
    }

    Component.onCompleted: {
        if (controller) controller.loadData()
    }

    // Контейнер таблицы. Именно он отвечает за отступы и скругление
    Rectangle {
        anchors.fill: parent
        anchors.margins: 10
        color: "transparent" // под таблицей виден общий узор
        radius: 8
        clip: true // Это свойство обрезает квадратные края таблицы под наш радиус

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // --- ЗАГОЛОВКИ СТОЛБЦОВ ---
            HorizontalHeaderView {
                id: header
                syncView: table
                Layout.fillWidth: true
                // Отключаем выделение в шапке, чтобы убрать синюю подсветку
                selectionModel: null

                delegate: Rectangle {
                    required property string display
                    implicitWidth: 150
                    implicitHeight: 35
                    color: "#252526" // Темно-серый цвет шапки
                    border.color: "#111111"
                    border.width: 1

                    Text {
                        text: display
                        anchors.centerIn: parent
                        color: "#cccccc" // Светло-серый текст
                        font.bold: true
                        font.pixelSize: 14
                    }
                }
            }

            // --- САМА ТАБЛИЦА ---
            TableView {
                id: table
                Layout.fillWidth: true
                Layout.fillHeight: true // Заставляем таблицу занять всё оставшееся место
                clip: true

                model: controller ? controller.model : null

                selectionModel: ItemSelectionModel {}
                selectionMode: TableView.SingleSelection

                // Полосы прокрутки
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                ScrollBar.horizontal: ScrollBar { policy: ScrollBar.AsNeeded }

                delegate: Rectangle {
                    required property bool selected
                    required property string display
                    required property int row
                    required property int column

                    implicitWidth: 150
                    implicitHeight: 32

                    // Цвета: при выделении - синевато-серый, иначе чередование серых
                    color: selected ? "#3b4d61" : (row % 2 === 0 ? "#333333" : "#2a2a2a")
                    border.color: "#1a1a1a"
                    border.width: 1

                    Text {
                        text: display
                        anchors.centerIn: parent
                        color: "white"
                        font.pixelSize: 14
                        elide: Text.ElideRight
                        width: parent.width - 10
                        horizontalAlignment: Text.AlignHCenter
                    }

                    // Обработка клика для выделения
                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            table.selectionModel.setCurrentIndex(table.index(row, column), ItemSelectionModel.ClearAndSelect)
                        }
                    }
                }
            }
        }
    }
}