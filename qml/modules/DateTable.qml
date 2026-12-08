import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import QtQml.Models
import Gai

// Универсальная таблица: шапка, строки, выделение целой строки, скруглённые углы.
// Занимает всё предоставленное место, сама таблица по высоте не больше своих строк.
// Модель - любой QAbstractTableModel (TableModel из src/include).
Item {
    id: root

    property var model: null
    property int headerHeight: 35
    property int rowHeight: 32
    property int radius: 8

    readonly property int columnCount: view.columns
    readonly property int rowCount: view.rows
    readonly property bool hasSelection: view.selectionModel ? view.selectionModel.hasSelection : false
    // номер выделенной строки или -1
    readonly property int selectedRow: {
        const list = view.selectionModel ? view.selectionModel.selectedIndexes : []
        return list.length > 0 ? list[0].row : -1
    }

    function headerName(column) {
        return view.model ? view.model.headerData(column, Qt.Horizontal, Qt.DisplayRole) : ""
    }

    function cellValue(row, column) {
        return view.model ? view.model.data(view.index(row, column), Qt.DisplayRole) : undefined
    }

    function clearSelection() {
        if (view.selectionModel)
            view.selectionModel.clear()
    }

    Item {
        id: tableBox
        width: parent.width
        height: Math.min(parent.height, root.headerHeight + view.rows * root.rowHeight)

        // Маска скругляет все четыре угла, в том числе при прокрутке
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
                syncView: view
                Layout.fillWidth: true
                clip: true
                selectionModel: null // без синей подсветки в шапке

                delegate: Rectangle {
                    id: headerCell
                    required property string display
                    required property int column
                    readonly property bool sorted: root.model && root.model.sortKey === display
                    implicitWidth: 150
                    implicitHeight: root.headerHeight
                    color: Theme.card
                    border.color: Theme.border
                    border.width: 1

                    // клик по заголовку - сортировка, повторный клик - обратный порядок
                    TapHandler { onTapped: if (root.model) root.model.sortByColumn(headerCell.column) }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }

                    Text {
                        text: parent.display + (parent.sorted ? (root.model.sortAscending ? " ▲" : " ▼") : "")
                        anchors.centerIn: parent
                        width: parent.width - 10
                        elide: Text.ElideRight
                        horizontalAlignment: Text.AlignHCenter
                        color: Theme.text
                        font.bold: true
                        font.pixelSize: Theme.fs(14)
                    }
                }
            }

            // --- САМА ТАБЛИЦА ---
            ScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                TableView {
                    id: view

                    readonly property int idWidth: 80
                    readonly property int minColumnWidth: 150

                    model: root.model
                    boundsBehavior: Flickable.StopAtBounds

                    selectionModel: ItemSelectionModel { model: view.model }
                    selectionBehavior: TableView.SelectRows
                    selectionMode: TableView.SingleSelection
                    pointerNavigationEnabled: false // клик обрабатываем сами

                    // id узкий, остальные столбцы делят остаток; не хватает места - горизонтальная прокрутка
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
                    onWidthChanged: Qt.callLater(view.forceLayout)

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
                        implicitHeight: root.rowHeight

                        color: selected ? Theme.accentSoft
                                        : (row % 2 === 0 ? Theme.rowEven : Theme.rowOdd)
                        border.color: Theme.statusBar
                        border.width: 1

                        Text {
                            text: cell.display ?? ""
                            textFormat: Text.PlainText
                            anchors.centerIn: parent
                            width: parent.width - 10
                            elide: Text.ElideRight
                            horizontalAlignment: Text.AlignHCenter
                            color: Theme.text
                            font.pixelSize: Theme.fs(14)
                        }

                        TapHandler {
                            onTapped: {
                                const index = view.index(cell.row, cell.column)
                                view.forceActiveFocus() // чтобы работали стрелки
                                view.selectionModel.setCurrentIndex(index, ItemSelectionModel.NoUpdate)
                                view.selectRow(index)
                            }
                        }
                    }

                    // перемещение стрелками тоже выделяет строку
                    Connections {
                        target: view.selectionModel
                        function onCurrentChanged(current, previous) {
                            if (current.valid)
                                view.selectRow(current)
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
        radius: root.radius
        visible: false
        layer.enabled: true
    }

    // Скруглённый контур поверх таблицы
    Rectangle {
        anchors.fill: tableBox
        visible: view.columns > 0
        color: "transparent"
        radius: root.radius
        border.width: 1
        border.color: Theme.border
    }
}
