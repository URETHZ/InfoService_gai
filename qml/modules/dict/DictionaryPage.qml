import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import QtQml.Models

Page {
    id: page
    property var controller

    readonly property int headerHeight: 35
    readonly property int rowHeight: 32
    readonly property int tableRadius: 8

    background: null // прозрачно: виден узор рабочей области

    Shortcut {
        sequence: "F5"
        enabled: page.visible // иначе скрытые старые страницы тоже ловят F5
        onActivated: if (page.controller) page.controller.loadData()
    }

    Component.onCompleted: {
        if (controller) controller.loadData()
    }

    // Рамка таблицы: по центру страницы, одинаковые отступы со всех сторон
    Rectangle {
        anchors.fill: parent
        anchors.margins: 8
        color: "transparent"
        radius: 8
        border.width: 1
        border.color: "#45464a"

        Item {
            id: tableArea
            anchors.fill: parent
            anchors.margins: 6

            // Сама таблица: высота по строкам, но не больше доступной.
            // Маска скругляет все четыре угла, в том числе при прокрутке
            Item {
                id: tableBox
                width: parent.width
                height: Math.min(parent.height,
                                 page.headerHeight + table.rows * page.rowHeight)

                layer.enabled: true
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: tableMask
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1.0
                }

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0

                    // --- ЗАГОЛОВКИ СТОЛБЦОВ ---
                    HorizontalHeaderView {
                        id: header
                        syncView: table
                        Layout.fillWidth: true
                        clip: true
                        // Отключаем выделение в шапке, чтобы убрать синюю подсветку
                        selectionModel: null

                        delegate: Rectangle {
                            required property string display
                            implicitWidth: 150
                            implicitHeight: page.headerHeight
                            color: "#252526" // Темно-серый цвет шапки
                            border.color: "#111111"
                            border.width: 1

                            Text {
                                text: parent.display
                                anchors.centerIn: parent
                                width: parent.width - 10
                                elide: Text.ElideRight
                                horizontalAlignment: Text.AlignHCenter
                                color: "#cccccc" // Светло-серый текст
                                font.bold: true
                                font.pixelSize: 14
                            }
                        }
                    }

                    // --- САМА ТАБЛИЦА ---
                    ScrollView {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true

                        TableView {
                            id: table

                            readonly property int idWidth: 80
                            readonly property int minColumnWidth: 150

                            model: page.controller ? page.controller.model : null
                            boundsBehavior: Flickable.StopAtBounds

                            selectionModel: ItemSelectionModel { model: table.model }
                            selectionBehavior: TableView.SelectRows
                            selectionMode: TableView.SingleSelection
                            pointerNavigationEnabled: false // клик обрабатываем сами

                            // Столбцы растягиваются на всю ширину: id узкий, остальные делят остаток.
                            // Если места не хватает, появляется горизонтальная прокрутка
                            columnWidthProvider: function(column) {
                                const hasId = columns > 1
                                            && model.headerData(0, Qt.Horizontal, Qt.DisplayRole) === "id"
                                if (hasId && column === 0)
                                    return idWidth

                                const fixed = hasId ? idWidth : 0
                                const count = Math.max(1, columns - (hasId ? 1 : 0))
                                const share = Math.max(minColumnWidth, Math.floor((width - fixed) / count))

                                // последний столбец забирает пиксели, потерянные при округлении
                                if (column === columns - 1)
                                    return Math.max(minColumnWidth, width - fixed - share * (count - 1))
                                return share
                            }
                            onWidthChanged: Qt.callLater(table.forceLayout)

                            // Выделяет всю строку, в которой находится ячейка
                            function selectRow(index) {
                                selectionModel.select(index, ItemSelectionModel.ClearAndSelect
                                                             | ItemSelectionModel.Rows)
                            }

                            delegate: Rectangle {
                                id: cell
                                required property bool selected
                                required property var display
                                required property int row
                                required property int column

                                implicitWidth: 150
                                implicitHeight: page.rowHeight

                                // Выделенная строка - синяя, остальные чередуются серым
                                color: selected ? "#04395e" : (row % 2 === 0 ? "#333333" : "#2a2a2a")
                                border.color: "#1a1a1a"
                                border.width: 1

                                Text {
                                    text: cell.display ?? ""
                                    textFormat: Text.PlainText
                                    anchors.centerIn: parent
                                    width: parent.width - 10
                                    elide: Text.ElideRight
                                    horizontalAlignment: Text.AlignHCenter
                                    color: "white"
                                    font.pixelSize: 14
                                }

                                TapHandler {
                                    onTapped: {
                                        const index = table.index(cell.row, cell.column)
                                        table.forceActiveFocus() // чтобы работали стрелки
                                        table.selectionModel.setCurrentIndex(index, ItemSelectionModel.NoUpdate)
                                        table.selectRow(index)
                                    }
                                }
                            }

                            // Перемещение стрелками тоже выделяет строку
                            Connections {
                                target: table.selectionModel
                                function onCurrentChanged(current, previous) {
                                    if (current.valid)
                                        table.selectRow(current)
                                }
                            }
                        }
                    }
                }
            }

            // Форма маски (сама не отображается)
            Rectangle {
                id: tableMask
                width: tableBox.width
                height: tableBox.height
                radius: page.tableRadius
                visible: false
                layer.enabled: true
            }

            // Скруглённый контур поверх таблицы
            Rectangle {
                anchors.fill: tableBox
                visible: table.columns > 0
                color: "transparent"
                radius: page.tableRadius
                border.width: 1
                border.color: "#45464a"
            }
        }
    }
}
