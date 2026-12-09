import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQml.Models
import Gai

// Раздел «Угоны» (TheftsBackend из OWNERS.dll). Ключ записи - скрытый столбец «id».
// Автомобиль подбирается поиском (CarSearchField).
Page {
    id: page

    property var controller

    readonly property int headerHeight: 35
    readonly property int rowHeight: 32
    readonly property int tableRadius: 8

    readonly property var statusOptions: ["В розыске", "Не в розыске"]

    property string editorMode: ""
    property var editorFields: []
    property var editorId: null
    property string editorCar: ""
    property string editorSummary: ""
    readonly property bool editorOpen: editorMode !== ""

    property bool showActiveOnly: false

    background: null

    Component.onCompleted: {
        if (!controller) {
            console.error("Не удалось загрузить TheftsBackend из OWNERS.dll")
            return
        }
        controller.loadData()
    }

    Connections {
        target: page.controller
        ignoreUnknownSignals: true
        function onErrorOccurred() {
            if (page.controller.lastError !== "")
                queryPanel.expand()
        }
    }

    Shortcut {
        sequence: "F5"
        enabled: page.visible
        onActivated: page.refresh()
    }

    function refresh() {
        if (!controller)
            return
        showActiveOnly ? controller.loadActive() : controller.loadData()
    }

    function selectedRow() { return dataTable.selectedRow }

    function modelValue(row, name) {
        const v = controller.model.value(row, name)
        return v === undefined ? null : v
    }

    function openEditor(mode) {
        if (!controller)
            return
        const row = mode !== "add" ? selectedRow() : -1
        if (mode !== "add" && row < 0)
            return

        editorId = null
        editorCar = ""
        editorSummary = ""
        editorFields = []

        if (mode === "add") {
            editorFields = [
                { name: "Гос. номер", label: "Автомобиль", kind: "carSearch", value: "", optional: false },
                { name: "Дата угона", label: "Дата угона", kind: "text",
                  value: Qt.formatDate(new Date(), "dd.MM.yyyy"), optional: false },
                { name: "Статус",     label: "Статус",     kind: "options",
                  value: "В розыске", optional: false, options: page.statusOptions }
            ]
        } else {
            const id = Number(modelValue(row, "id") ?? 0)
            if (id <= 0)
                return
            editorId = id
            editorCar = String(modelValue(row, "Гос. номер") ?? "")
            if (mode === "edit") {
                editorFields = [
                    { name: "Дата угона", label: "Дата угона", kind: "text",
                      value: String(modelValue(row, "Дата угона") ?? ""), optional: false },
                    { name: "Статус",     label: "Статус",     kind: "options",
                      value: String(modelValue(row, "Статус") ?? "В розыске"),
                      optional: false, options: page.statusOptions }
                ]
            } else {
                const lines = []
                for (let c = 0; c < dataTable.columnCount; ++c)
                    lines.push(dataTable.headerName(c) + ": " + String(dataTable.cellValue(row, c) ?? ""))
                editorSummary = lines.join("\n")
            }
        }
        editorMode = mode
    }

    function closeEditor() { editorMode = "" }

    function saveEditor() {
        if (!editorOpen || !controller)
            return
        if (editorMode === "delete") {
            controller.removeRow(editorId)
            closeEditor()
            return
        }
        const values = overlay.contentItem ? overlay.contentItem.collect() : null
        if (!values)
            return
        if (editorMode === "add")
            controller.addRow(values)
        else
            controller.editRow(editorId, values)
        closeEditor()
    }

    function runUserQuery() {
        if (controller)
            controller.executeUserQuery(queryPanel.sqlText)
    }

    Shortcut {
        sequence: "Esc"
        enabled: page.editorOpen
        onActivated: page.closeEditor()
    }

    Item {
        id: content
        anchors.fill: parent
        anchors.margins: 8

        DateTable {
            id: dataTable
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: queryPanel.top
            anchors.bottomMargin: 4
            model: page.controller ? page.controller.model : null
            headerHeight: page.headerHeight
            rowHeight: page.rowHeight
            radius: page.tableRadius
        }

        QueryPanel {
            id: queryPanel
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            errorMessage: page.controller ? page.controller.lastError : ""
            buttonsWidth: Math.max(200, page.width * 0.2)
            minPanelHeight: 176
            panelHeight: 180
            onRunRequested: page.runUserQuery()

            buttons: Component {
                ColumnLayout {
                    spacing: 4

                    PanelButton {
                        text: qsTr("Добавить")
                        visible: page.controller ? page.controller.canAdd : false
                        onClicked: page.openEditor("add")
                    }
                    PanelButton {
                        text: qsTr("Удалить")
                        visible: page.controller ? page.controller.canDelete : false
                        enabled: dataTable.hasSelection
                        onClicked: page.openEditor("delete")
                    }
                    PanelButton {
                        text: qsTr("Изменить")
                        visible: page.controller ? page.controller.canEdit : false
                        enabled: dataTable.hasSelection
                        onClicked: page.openEditor("edit")
                    }
                    PanelButton {
                        text: page.showActiveOnly ? qsTr("Все заявления") : qsTr("В розыске")
                        visible: page.controller ? page.controller.canSelect : false
                        accent: page.showActiveOnly ? Theme.accent : Theme.panel
                        textColor: page.showActiveOnly ? Theme.onaccent : Theme.text
                        onClicked: { page.showActiveOnly = !page.showActiveOnly; page.refresh() }
                    }

                    Item { Layout.fillHeight: true }

                    PanelButton {
                        text: qsTr("Выполнить SQL-запрос")
                        accent: Theme.accent
                        visible: page.controller ? page.controller.canSelect : false
                        onClicked: page.runUserQuery()
                    }
                }
            }
        }
    }

    EditorOverlay {
        id: overlay
        anchors.fill: parent
        open: page.editorOpen
        onCancelRequested: page.closeEditor()

        content: Component {
            ColumnLayout {
                id: form
                spacing: 14

                function collect() {
                    const values = {}
                    for (let i = 0; i < editorRepeater.count; ++i) {
                        const item = editorRepeater.itemAt(i)
                        if (!item)
                            continue
                        const val = item.fieldValue()
                        if (val === "" && !item.optional)
                            return null
                        values[item.fieldName] = val
                    }
                    return values
                }

                Text {
                    visible: page.editorMode === "edit" || page.editorMode === "delete"
                    text: qsTr("Автомобиль: %1").arg(page.editorCar)
                    textFormat: Text.PlainText
                    color: Theme.text
                    font.pixelSize: Theme.fs(15)
                    Layout.fillWidth: true
                }

                ColumnLayout {
                    visible: page.editorMode === "delete"
                    Layout.fillWidth: true
                    Layout.minimumWidth: 140
                    Layout.preferredWidth: 300
                    spacing: 6

                    Text {
                        text: qsTr("Удалить заявление об угоне?")
                        color: Theme.text
                        font.pixelSize: Theme.fs(16)
                        Layout.fillWidth: true
                    }
                    Text {
                        text: page.editorSummary
                        textFormat: Text.PlainText
                        color: Theme.textMuted
                        font.pixelSize: Theme.fs(13)
                        wrapMode: Text.Wrap
                        maximumLineCount: 12
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                GridLayout {
                    visible: page.editorMode !== "delete"
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: 12
                    rowSpacing: 10

                    Repeater {
                        id: editorRepeater
                        model: page.editorFields

                        delegate: ColumnLayout {
                            id: fieldBox

                            required property var modelData
                            required property int index

                            readonly property string fieldName: modelData.name
                            readonly property string fieldLabel: modelData.label ?? modelData.name
                            readonly property string kind: modelData.kind ?? "text"
                            readonly property bool optional: modelData.optional ?? false
                            readonly property bool filled: fieldValue() !== ""
                            property alias input: input

                            function fieldValue() {
                                if (kind === "carSearch")
                                    return carSearch.selectedPlate
                                if (kind === "options")
                                    return statusCombo.currentText
                                return input.text.trim()
                            }

                            function restoreSelection() {
                                if (kind !== "options")
                                    return
                                const opts = modelData.options ?? []
                                const i = opts.indexOf(String(modelData.value ?? ""))
                                statusCombo.currentIndex = i >= 0 ? i : (opts.length > 0 ? 0 : -1)
                            }

                            Layout.fillWidth: true
                            Layout.preferredWidth: kind === "carSearch" ? 500 : 240
                            Layout.minimumWidth: kind === "carSearch" ? 400 : 160
                            Layout.columnSpan: kind === "carSearch" ? 2 : 1
                            spacing: 4

                            Text {
                                text: fieldBox.fieldLabel + (fieldBox.optional ? "" : " *")
                                textFormat: Text.PlainText
                                color: Theme.text
                                font.pixelSize: Theme.fs(13)
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            // Поиск автомобиля (как подбор владельца по ФИО)
                            CarSearchField {
                                id: carSearch
                                visible: fieldBox.kind === "carSearch"
                                Layout.fillWidth: true
                                controller: page.controller
                            }

                            // Статус: В розыске / Не в розыске
                            ComboBox {
                                id: statusCombo
                                visible: fieldBox.kind === "options"
                                Layout.fillWidth: true
                                Layout.preferredHeight: 32
                                model: fieldBox.modelData.options ?? []
                                font.pixelSize: Theme.fs(14)
                                leftPadding: 10
                                rightPadding: 28

                                Component.onCompleted: fieldBox.restoreSelection()

                                background: Rectangle {
                                    radius: Theme.radiusControl
                                    color: Theme.inputBg
                                    border.width: 1
                                    border.color: statusCombo.activeFocus ? Theme.accent : Theme.border
                                }
                                contentItem: Text {
                                    text: statusCombo.currentText
                                    color: statusCombo.currentText === "" ? Theme.textDisabled : Theme.text
                                    font: statusCombo.font
                                    verticalAlignment: Text.AlignVCenter
                                    elide: Text.ElideRight
                                }
                                indicator: Text {
                                    x: statusCombo.width - width - 10
                                    y: (statusCombo.height - height) / 2
                                    text: "▾"
                                    color: Theme.textMuted
                                    font.pixelSize: Theme.fs(12)
                                }
                                delegate: ItemDelegate {
                                    id: stItem
                                    required property var modelData
                                    required property int index
                                    width: statusCombo.width
                                    height: 30
                                    highlighted: statusCombo.highlightedIndex === index
                                    contentItem: Text {
                                        text: String(stItem.modelData ?? "")
                                        color: Theme.text
                                        font.pixelSize: Theme.fs(14)
                                        verticalAlignment: Text.AlignVCenter
                                        elide: Text.ElideRight
                                    }
                                    background: Rectangle {
                                        color: stItem.highlighted ? Theme.hover : "transparent"
                                    }
                                }
                                popup: Popup {
                                    y: statusCombo.height + 2
                                    width: statusCombo.width
                                    padding: 1
                                    implicitHeight: Math.min(stList.contentHeight + 2, 200)
                                    contentItem: ListView {
                                        id: stList
                                        clip: true
                                        model: statusCombo.popup.visible ? statusCombo.delegateModel : null
                                        currentIndex: statusCombo.highlightedIndex
                                        ScrollIndicator.vertical: ScrollIndicator { }
                                    }
                                    background: Rectangle {
                                        radius: Theme.radiusControl
                                        color: Theme.card
                                        border.width: 1
                                        border.color: Theme.border
                                    }
                                }
                            }

                            TextField {
                                id: input
                                visible: fieldBox.kind === "text"
                                Layout.fillWidth: true
                                Layout.preferredHeight: 32
                                text: fieldBox.modelData.value
                                placeholderText: fieldBox.fieldName.indexOf("Дата") === 0 ? "ДД.ММ.ГГГГ" : ""
                                maximumLength: 10
                                validator: RegularExpressionValidator { regularExpression: /[0-9.]{0,10}/ }
                                placeholderTextColor: Theme.textDisabled
                                color: Theme.text
                                selectionColor: Theme.accent
                                selectByMouse: true
                                font.pixelSize: Theme.fs(14)
                                leftPadding: 10
                                rightPadding: 10
                                verticalAlignment: TextInput.AlignVCenter
                                background: Rectangle {
                                    radius: Theme.radiusControl
                                    color: Theme.inputBg
                                    border.width: 1
                                    border.color: input.activeFocus ? Theme.accent : Theme.border
                                }
                                onAccepted: page.saveEditor()
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.alignment: Qt.AlignRight
                    spacing: 8

                    PanelButton {
                        text: page.editorMode === "delete" ? qsTr("Удалить") : qsTr("Сохранить")
                        accent: page.editorMode === "delete" ? Theme.dangerButton : Theme.accent
                        Layout.fillWidth: false
                        Layout.preferredWidth: 100
                        Layout.preferredHeight: 32
                        enabled: {
                            if (page.editorMode === "delete")
                                return true
                            const n = editorRepeater.count
                            for (let i = 0; i < n; ++i) {
                                const item = editorRepeater.itemAt(i)
                                if (item && !item.optional && !item.filled)
                                    return false
                            }
                            return n > 0
                        }
                        onClicked: page.saveEditor()
                    }
                    PanelButton {
                        text: qsTr("Отмена")
                        accent: Theme.panel
                        textColor: Theme.text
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