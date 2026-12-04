import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQml.Models
import Gai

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

    // Редактор записи (добавление и изменение)
    property string editorMode: ""   // "" - закрыт, "add", "edit" или "delete"
    property var editorFields: []    // [{ name, value }]
    property var editorId: null      // id изменяемой или удаляемой записи
    property string editorSummary: "" // значения удаляемой записи для подтверждения
    readonly property bool editorOpen: editorMode !== ""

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
        property color textColor: "#ffffff"

        Layout.fillWidth: true
        Layout.preferredHeight: 28
        hoverEnabled: true
        focusPolicy: Qt.NoFocus

        contentItem: Text {
            text: btn.text
            color: btn.enabled ? btn.textColor : "#808080"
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

    // Выделенная в таблице строка или -1
    function selectedRow() {
        return dataTable.selectedRow
    }

    // Открывает панель. Режимы: "add", "edit" и "delete" (подтверждение).
    // Поля берутся из столбцов таблицы, кроме id. Для изменения они заполняются
    // данными выделенной строки
    function openEditor(mode) {
        if (!controller)
            return
        const row = mode !== "add" ? selectedRow() : -1
        if (mode !== "add" && row < 0)
            return

        const fields = []
        const lines = []
        let idValue = null
        for (let c = 0; c < dataTable.columnCount; ++c) {
            const name = dataTable.headerName(c)
            const value = row >= 0 ? dataTable.cellValue(row, c) : ""
            lines.push(name + ": " + String(value ?? ""))
            if (name === "id")
                idValue = value
            else
                fields.push({ name: name, value: String(value ?? "") })
        }
        if (mode !== "add" && idValue === null)
            return                       // без id запись не определить
        if (fields.length === 0)
            fields.push({ name: "Название", value: "" }) // пустой справочник: столбцов в модели нет

        editorFields = mode === "delete" ? [] : fields
        editorSummary = lines.join("\n")
        editorId = idValue === null ? null : Number(idValue)
        editorMode = mode
    }

    function closeEditor() {
        editorMode = ""
    }

    // Отправляет значения в dll. Таблицу и ошибки (в поле ответа) дальше ведёт сама dll
    function saveEditor() {
        if (!editorOpen || !controller)
            return
        if (editorMode === "delete") {
            controller.removeRow(editorId)
            closeEditor()
            return
        }
        const values = {}
        for (let i = 0; i < editorRepeater.count; ++i) {
            const item = editorRepeater.itemAt(i)
            if (!item)
                continue
            const text = item.input.text.trim()
            if (text === "")
                return
            values[item.fieldName] = text
        }
        if (editorMode === "add")
            controller.addRow(values)
        else
            controller.editRow(editorId, values)
        closeEditor()
    }

    // Ошибка при свёрнутом блоке: раскрываем его, иначе её не будет видно
    Connections {
        target: page.controller
        function onErrorOccurred() {
            if (page.controller.lastError !== "" && page.panelCollapsed)
                page.togglePanel()
        }
    }

    Shortcut {
        sequence: "Esc"
        enabled: page.editorOpen
        onActivated: page.closeEditor()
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

        // Таблица: занимает всё место над блоком и подстраивается под его высоту
        DateTable {
            id: dataTable
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: splitBar.top
            anchors.bottomMargin: 4
            model: page.controller ? page.controller.model : null
            headerHeight: page.headerHeight
            rowHeight: page.rowHeight
            radius: page.tableRadius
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
                            onClicked: page.openEditor("add")
                        }
                        PanelButton {
                            id: deleteButton
                            text: "Удалить"
                            visible: page.controller ? page.controller.canDelete : false
                            enabled: dataTable.hasSelection
                            onClicked: page.openEditor("delete")
                        }
                        PanelButton {
                            id: editButton
                            text: "Изменить"
                            visible: page.controller ? page.controller.canEdit : false
                            enabled: dataTable.hasSelection
                            onClicked: page.openEditor("edit")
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

    // --- РЕДАКТОР ЗАПИСИ: поверх всего модуля ---
    Item {
        id: editorLayer
        anchors.fill: parent
        z: 100
        opacity: page.editorOpen ? 1 : 0
        visible: page.editorOpen || opacity > 0
        Behavior on opacity { NumberAnimation { duration: 120 } }

        // Клик мимо полей и кнопок = «Отмена». Он же не пускает клики к таблице под слоем
        MouseArea {
            anchors.fill: parent
            onClicked: page.closeEditor()
        }

        // Затемнение вокруг панели: у её границы непрозрачное, к краю модуля исчезает,
        // а на половине пути уже полностью прозрачное
        Canvas {
            id: halo
            anchors.fill: parent

            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            Connections {
                target: editorRow
                function onXChanged() { halo.requestPaint() }
                function onYChanged() { halo.requestPaint() }
                function onWidthChanged() { halo.requestPaint() }
                function onHeightChanged() { halo.requestPaint() }
            }
            onVisibleChanged: if (visible) requestPaint()

            onPaint: {
                const ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)

                const x = editorRow.x, y = editorRow.y
                const w = editorRow.width, h = editorRow.height
                // ширина затухания с каждой стороны - половина зазора до края модуля
                const fl = x / 2
                const fr = (width - x - w) / 2
                const ft = y / 2
                const fb = (height - y - h) / 2
                const opaque = "rgba(30, 30, 30, 1)"
                const clear = "rgba(30, 30, 30, 0)"

                function band(x0, y0, x1, y1, rx, ry, rw, rh) {
                    if (rw <= 0 || rh <= 0)
                        return
                    const g = ctx.createLinearGradient(x0, y0, x1, y1)
                    g.addColorStop(0, opaque)
                    g.addColorStop(1, clear)
                    ctx.fillStyle = g
                    ctx.fillRect(rx, ry, rw, rh)
                }
                // угол: эллипс с центром в углу панели, ax и ay - его полуоси
                function corner(cx, cy, ax, ay, qx, qy) {
                    if (ax <= 0 || ay <= 0)
                        return
                    ctx.save()
                    ctx.beginPath()
                    ctx.rect(qx < 0 ? cx - ax : cx, qy < 0 ? cy - ay : cy, ax, ay)
                    ctx.clip()
                    ctx.translate(cx, cy)
                    ctx.scale(ax, ay)
                    const g = ctx.createRadialGradient(0, 0, 0, 0, 0, 1)
                    g.addColorStop(0, opaque)
                    g.addColorStop(1, clear)
                    ctx.fillStyle = g
                    ctx.fillRect(-1, -1, 2, 2)
                    ctx.restore()
                }

                ctx.fillStyle = opaque
                ctx.fillRect(x, y, w, h)
                band(x, 0, x - fl, 0, x - fl, y, fl, h)                 // слева
                band(x + w, 0, x + w + fr, 0, x + w, y, fr, h)          // справа
                band(0, y, 0, y - ft, x, y - ft, w, ft)                 // сверху
                band(0, y + h, 0, y + h + fb, x, y + h, w, fb)          // снизу
                corner(x, y, fl, ft, -1, -1)
                corner(x + w, y, fr, ft, 1, -1)
                corner(x, y + h, fl, fb, -1, 1)
                corner(x + w, y + h, fr, fb, 1, 1)
            }
        }

        // Панель с полями и кнопками. Её фон не пропускает клики, но клик по пустому
        // месту панели доходит до слоя ниже и тоже закрывает редактор
        Rectangle {
            id: editorRow
            width: Math.min(editorLayer.width - 32, editorRowLayout.implicitWidth + 32)
            height: editorRowLayout.implicitHeight + 32
            x: Math.round((editorLayer.width - width) / 2)
            y: Math.round((editorLayer.height - height) / 2)
            color: "#252526"
            radius: 10
            border.width: 1
            border.color: "#45464a"

            RowLayout {
                id: editorRowLayout
                anchors.fill: parent
                anchors.margins: 16
                spacing: 12

                // Подтверждение удаления: вопрос и значения записи
                ColumnLayout {
                    visible: page.editorMode === "delete"
                    Layout.fillWidth: true
                    Layout.minimumWidth: 140
                    Layout.preferredWidth: 260
                    spacing: 6

                    Text {
                        text: "Удалить запись?"
                        color: "#d4d4d4"
                        font.pixelSize: 16
                        Layout.fillWidth: true
                    }
                    Text {
                        text: page.editorSummary
                        textFormat: Text.PlainText
                        color: "#8b8b8b"
                        font.pixelSize: 13
                        wrapMode: Text.Wrap
                        maximumLineCount: 5
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                Repeater {
                    id: editorRepeater
                    model: page.editorFields

                    delegate: ColumnLayout {
                        id: fieldBox
                        required property var modelData
                        required property int index
                        readonly property string fieldName: modelData.name
                        readonly property bool filled: input.text.trim() !== ""
                        property alias input: input

                        Layout.fillWidth: true
                        Layout.minimumWidth: 140
                        Layout.preferredWidth: 220
                        spacing: 4

                        Text {
                            text: fieldBox.fieldName
                            textFormat: Text.PlainText
                            color: "#8b8b8b"
                            font.pixelSize: 13
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        TextField {
                            id: input
                            Layout.fillWidth: true
                            Layout.preferredHeight: 32
                            text: fieldBox.modelData.value
                            color: "#d4d4d4"
                            selectionColor: "#264f78"
                            selectByMouse: true
                            font.pixelSize: 14
                            leftPadding: 10
                            rightPadding: 10
                            verticalAlignment: TextInput.AlignVCenter
                            background: Rectangle {
                                radius: 6
                                color: "#1e1e1e"
                                border.width: 1
                                border.color: input.activeFocus ? "#0e639c" : "#45464a"
                            }
                            onAccepted: page.saveEditor()
                            Component.onCompleted: {
                                if (fieldBox.index === 0) {
                                    forceActiveFocus()
                                    selectAll()
                                }
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.alignment: Qt.AlignBottom
                    spacing: 8

                    PanelButton {
                        text: page.editorMode === "delete" ? "Удалить" : "Сохранить"
                        accent: page.editorMode === "delete" ? "#a1260d" : "#0e639c"
                        Layout.fillWidth: false
                        Layout.preferredWidth: 100
                        Layout.preferredHeight: 32
                        enabled: {
                            if (page.editorMode === "delete")
                                return true
                            const n = editorRepeater.count
                            for (let i = 0; i < n; ++i) {
                                if (!editorRepeater.itemAt(i)?.filled)
                                    return false
                            }
                            return n > 0
                        }
                        onClicked: page.saveEditor()
                    }
                    PanelButton {
                        text: "Отмена"
                        accent: "#c8c8c8"
                        textColor: "#1e1e1e"
                        Layout.fillWidth: false
                        Layout.preferredWidth: 100
                        Layout.preferredHeight: 32
                        onClicked: page.closeEditor()
                    }
                }
            }
        }
    }
}
