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

    // Нижний блок (кнопки, запрос, ответ)
    readonly property int splitBarHeight: 18  // полоска с кнопкой сворачивания и границей
    readonly property int minPanelHeight: 144  // меньше нельзя: перестанут помещаться кнопки
    readonly property int minTableHeight: 120  // таблице всегда остаётся место
    property real panelHeight: 170             // желаемая высота, меняется перетаскиванием
    property bool panelCollapsed: false

    background: null // прозрачно: виден узор рабочей области

    Shortcut {
        sequence: "F5"
        enabled: page.visible // иначе скрытые старые страницы тоже ловят F5
        onActivated: if (page.controller) page.controller.loadData()
    }

    Component.onCompleted: {
        if (controller) controller.loadData()
    }

    // Кнопка нижней панели
    component PanelButton: Button {
        id: btn
        property color accent: "#3a3d41"

        Layout.fillWidth: true
        Layout.preferredHeight: 28
        hoverEnabled: true
        focusPolicy: Qt.NoFocus

        contentItem: Text {
            text: btn.text
            color: btn.enabled ? "#ffffff" : "#808080"
            font.pixelSize: 14
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle {
            radius: 6
            color: !btn.enabled ? "#2a2a2c"
                 : btn.down ? Qt.darker(btn.accent, 1.2)
                 : btn.hovered ? Qt.lighter(btn.accent, 1.15)
                 : btn.accent
        }
    }

    // Сворачивает блок до одной полоски или разворачивает обратно
    function togglePanel() {
        content.animateBody = true
        panelCollapsed = !panelCollapsed
    }

    // Отправляет текст из поля запроса. Таблицу обновляет сама dll
    function runUserQuery() {
        if (controller)
            controller.executeUserQuery(sqlInput.text)
    }

    Item {
        id: content
        anchors.fill: parent
        anchors.margins: 8

        // Предел высоты блока: таблице остаётся не меньше minTableHeight
        readonly property real maxBodyHeight: Math.max(page.minPanelHeight,
            height - page.splitBarHeight - page.minTableHeight - 4)

        // Фактическая высота блока: 0 в свёрнутом виде
        property real bodyHeight: page.panelCollapsed
            ? 0
            : Math.min(maxBodyHeight, Math.max(page.minPanelHeight, page.panelHeight))

        // Анимация только при сворачивании, чтобы не отставать от перетаскивания и ресайза
        property bool animateBody: false
        Behavior on bodyHeight {
            enabled: content.animateBody
            NumberAnimation {
                duration: 150
                easing.type: Easing.OutCubic
                onRunningChanged: if (!running) content.animateBody = false
            }
        }

        // Рамка таблицы: по центру страницы, одинаковые отступы со всех сторон.
        // Занимает всё место над блоком и подстраивается под его высоту
        Item {
            id: tableArea
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: splitBar.top
            anchors.bottomMargin: 4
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

        // --- ГРАНИЦА: тянется мышью, справа кнопка свернуть/развернуть ---
        Item {
            id: splitBar
            height: page.splitBarHeight
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: bottomBody.top

            Rectangle { // линия границы
                anchors.left: parent.left
                anchors.right: toggleButton.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                height: 1
                color: splitMouse.containsMouse || splitMouse.pressed ? "#0e639c" : "#45464a"
            }

            Rectangle { // ручка по центру
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: -19
                width: 40
                height: 4
                radius: 2
                visible: !page.panelCollapsed
                color: splitMouse.containsMouse || splitMouse.pressed ? "#0e639c" : "#6a6a6a"
            }

            MouseArea {
                id: splitMouse
                anchors.fill: parent
                anchors.rightMargin: toggleButton.width + 8
                hoverEnabled: true
                preventStealing: true
                cursorShape: page.panelCollapsed ? Qt.ArrowCursor : Qt.SizeVerCursor

                property real grabOffset: 0

                onPressed: (mouse) => {
                    grabOffset = mapToItem(content, mouse.x, mouse.y).y - splitBar.y
                }
                onPositionChanged: (mouse) => {
                    if (!pressed || page.panelCollapsed)
                        return
                    const y = mapToItem(content, mouse.x, mouse.y).y - grabOffset
                    page.panelHeight = Math.max(page.minPanelHeight,
                        Math.min(content.maxBodyHeight, content.height - y - page.splitBarHeight))
                }
                onDoubleClicked: page.togglePanel()
            }

            // Свернуть / развернуть. В свёрнутом виде остаётся только эта полоска
            Rectangle {
                id: toggleButton
                width: 30
                height: 16
                radius: 4
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                color: toggleMouse.pressed ? "#0e639c" : toggleMouse.containsMouse ? "#4a4d52" : "#3a3d41"

                Text {
                    anchors.centerIn: parent
                    text: page.panelCollapsed ? "▴" : "▾"
                    color: "#ffffff"
                    font.pixelSize: 12
                }

                MouseArea {
                    id: toggleMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: page.togglePanel()
                }

                ToolTip {
                    visible: toggleMouse.containsMouse
                    delay: 500
                    text: page.panelCollapsed ? "Развернуть панель" : "Свернуть панель"
                }
            }
        }

        // --- НИЖНИЙ БЛОК: кнопки слева, SQL-запрос и ответ справа ---
        Item {
            id: bottomBody
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: content.bodyHeight
            visible: height > 0.5
            clip: true

            // Содержимое не сжимается вместе с блоком, а просто обрезается
            Item {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: Math.max(bottomBody.height, page.minPanelHeight)

                // Блок кнопок. Кнопки без права не показываются и не занимают места
                Rectangle {
                    id: buttonsBlock
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: 150
                    color: "#252526"
                    radius: 8
                    border.width: 1
                    border.color: "#45464a"

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 4

                        PanelButton {
                            id: addButton
                            text: "Добавить"
                            visible: page.controller ? page.controller.canAdd : false
                            // TODO: реализация позже
                        }
                        PanelButton {
                            id: deleteButton
                            text: "Удалить"
                            visible: page.controller ? page.controller.canDelete : false
                            enabled: table.selectionModel ? table.selectionModel.hasSelection : false
                            // TODO: реализация позже
                        }
                        PanelButton {
                            id: editButton
                            text: "Изменить"
                            visible: page.controller ? page.controller.canEdit : false
                            enabled: table.selectionModel ? table.selectionModel.hasSelection : false
                            // TODO: реализация позже
                        }
                        Item { Layout.fillHeight: true } // прижимает «Выполнить» вниз
                        PanelButton {
                            id: runButton
                            text: "Выполнить"
                            accent: "#0e639c"
                            visible: page.controller ? page.controller.canSelect : false
                            onClicked: page.runUserQuery()
                        }
                    }
                }

                // Поле ответа: ошибка запроса или OK
                Rectangle {
                    id: errorBox
                    anchors.left: buttonsBlock.right
                    anchors.leftMargin: 8
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 56
                    color: "#1e1e1e"
                    radius: 8
                    border.width: 1
                    border.color: "#45464a"
                    clip: true

                    ScrollView {
                        id: errorScroll
                        anchors.fill: parent
                        anchors.margins: 2

                        TextArea {
                            id: errorOutput
                            readonly property string message: page.controller ? page.controller.lastError : ""
                            width: errorScroll.availableWidth
                            readOnly: true
                            wrapMode: TextArea.Wrap
                            selectByMouse: true
                            text: message !== "" ? message : "OK"
                            color: message !== "" ? "#f48771" : "#89d185"
                            selectionColor: "#264f78"
                            font.family: "Consolas"
                            font.pixelSize: 13
                            background: null
                        }
                    }
                }

                // Поле SQL-запроса (как консоль): занимает всё место над ответом
                Rectangle {
                    anchors.left: buttonsBlock.right
                    anchors.leftMargin: 8
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: errorBox.top
                    anchors.bottomMargin: 8
                    color: "#1e1e1e"
                    radius: 8
                    border.width: 1
                    border.color: sqlInput.activeFocus ? "#0e639c" : "#45464a"
                    clip: true

                    ScrollView {
                        id: sqlScroll
                        anchors.fill: parent
                        anchors.margins: 2

                        TextArea {
                            id: sqlInput
                            width: sqlScroll.availableWidth
                            wrapMode: TextArea.Wrap
                            selectByMouse: true
                            color: "#d4d4d4"
                            selectionColor: "#264f78"
                            font.family: "Consolas"
                            font.pixelSize: 14
                            placeholderText: "SQL-запрос, например: SELECT * FROM maindatabase.\"Город\"   (Ctrl+Enter - выполнить)"
                            placeholderTextColor: "#6a6a6a"
                            background: null

                            Keys.onPressed: (event) => {
                                if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                                        && (event.modifiers & Qt.ControlModifier)) {
                                    page.runUserQuery()
                                    event.accepted = true
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
