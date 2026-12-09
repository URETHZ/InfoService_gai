import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQml.Models
import Gai

// Раздел «Техосмотры» (InspectionsBackend из OWNERS.dll).
// Автомобиль подбирается поиском (CarSearchField), инспектор - из справочника.
Page {
    id: page

    property var controller

    readonly property int headerHeight: 35
    readonly property int rowHeight: 32
    readonly property int tableRadius: 8

    property string editorMode: ""          // "" | "add" | "edit" | "delete"
    property var editorFields: []
    property var editorId: null             // id записи (скрытый столбец)
    property string editorCar: ""
    property string editorSummary: ""
    readonly property bool editorOpen: editorMode !== ""

    property bool showOverdueOnly: false
    property var inspectorList: []          // [{ text, value }] из inspectorsModel

    background: null

    Component.onCompleted: {
        if (!controller) {
            console.error("Не удалось загрузить InspectionsBackend из OWNERS.dll")
            return
        }
        controller.loadData()
        controller.loadInspectors()
    }

    Connections {
        target: page.controller
        ignoreUnknownSignals: true
        function onErrorOccurred() {
            if (page.controller.lastError !== "")
                queryPanel.expand()
        }
        function onInspectorsLoaded() { page.inspectorList = page.buildInspectorList() }
    }

    Shortcut {
        sequence: "F5"
        enabled: page.visible
        onActivated: page.refresh()
    }

    function refresh() {
        if (!controller)
            return
        showOverdueOnly ? controller.loadOverdue() : controller.loadData()
    }

    function selectedRow() { return dataTable.selectedRow }

    function modelValue(row, name) {
        const v = controller.model.value(row, name)
        return v === undefined ? null : v
    }

    function buildInspectorList() {
        const list = []
        const m = controller ? controller.inspectorsModel : null
        if (!m)
            return list
        for (let r = 0; r < m.rowCount(); ++r)
            list.push({ text: String(m.value(r, "Инспектор") ?? ""),
                        value: String(m.value(r, "id") ?? "") })
        return list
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
                { name: "Гос. номер",   label: "Автомобиль",   kind: "carSearch",      value: "", optional: false },
                { name: "Дата ТО",      label: "Дата ТО",      kind: "text",
                  value: Qt.formatDate(new Date(), "dd.MM.yyyy"), optional: false },
                { name: "Пробег",       label: "Пробег, км",   kind: "text", value: "0", optional: false },
                { name: "Оплата ТО",    label: "Оплата ТО",    kind: "text", value: "0", optional: false },
                { name: "Оплата знака", label: "Оплата знака", kind: "text", value: "0", optional: false },
                { name: "Номер талона", label: "Номер талона", kind: "text", value: "", optional: false },
                { name: "Инспектор",    label: "Инспектор",    kind: "inspectorCombo", value: "", optional: true }
            ]
        } else {
            const id = Number(modelValue(row, "id") ?? 0)
            if (id <= 0)
                return
            editorId = id
            editorCar = String(modelValue(row, "Гос. номер") ?? "")
            if (mode === "edit") {
                editorFields = [
                    { name: "Дата ТО",      label: "Дата ТО",      kind: "text",
                      value: String(modelValue(row, "Дата ТО") ?? ""), optional: false },
                    { name: "Пробег",       label: "Пробег, км",   kind: "text",
                      value: String(modelValue(row, "Пробег") ?? ""), optional: false },
                    { name: "Оплата ТО",    label: "Оплата ТО",    kind: "text",
                      value: String(modelValue(row, "Оплата ТО") ?? ""), optional: false },
                    { name: "Оплата знака", label: "Оплата знака", kind: "text",
                      value: String(modelValue(row, "Оплата знака") ?? ""), optional: false },
                    { name: "Номер талона", label: "Номер талона", kind: "text",
                      value: String(modelValue(row, "Номер талона") ?? ""), optional: false },
                    { name: "Инспектор",    label: "Инспектор",    kind: "inspectorCombo",
                      value: String(modelValue(row, "id_Инспектора") ?? ""), optional: true }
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
                        text: page.showOverdueOnly ? qsTr("Все техосмотры") : qsTr("Просроченные")
                        visible: page.controller ? page.controller.canSelect : false
                        accent: page.showOverdueOnly ? Theme.accent : Theme.panel
                        textColor: page.showOverdueOnly ? Theme.onaccent : Theme.text
                        onClicked: { page.showOverdueOnly = !page.showOverdueOnly; page.refresh() }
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
                        text: qsTr("Удалить техосмотр?")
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
                                if (kind === "inspectorCombo")
                                    return inspectorCombo.currentIndex >= 0
                                           ? String(inspectorCombo.currentValue ?? "") : ""
                                return input.text.trim()
                            }

                            function restoreSelection() {
                                if (kind !== "inspectorCombo")
                                    return
                                const opts = page.inspectorList
                                const target = String(modelData.value ?? "")
                                let idx = -1
                                for (let i = 0; i < opts.length; ++i)
                                    if (String(opts[i].value) === target) { idx = i; break }
                                inspectorCombo.currentIndex = target === "" ? -1 : idx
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

                            // Инспектор: выбор из справочника
                            ComboBox {
                                id: inspectorCombo
                                visible: fieldBox.kind === "inspectorCombo"
                                Layout.fillWidth: true
                                Layout.preferredHeight: 32
                                model: page.inspectorList
                                textRole: "text"
                                valueRole: "value"
                                currentIndex: -1
                                font.pixelSize: Theme.fs(14)
                                leftPadding: 10
                                rightPadding: 28

                                Component.onCompleted: fieldBox.restoreSelection()
                                onModelChanged: fieldBox.restoreSelection()

                                background: Rectangle {
                                    radius: Theme.radiusControl
                                    color: Theme.inputBg
                                    border.width: 1
                                    border.color: inspectorCombo.activeFocus ? Theme.accent : Theme.border
                                }
                                contentItem: Text {
                                    text: inspectorCombo.currentText
                                    color: inspectorCombo.currentText === "" ? Theme.textDisabled : Theme.text
                                    font: inspectorCombo.font
                                    verticalAlignment: Text.AlignVCenter
                                    elide: Text.ElideRight
                                }
                                indicator: Text {
                                    x: inspectorCombo.width - width - 10
                                    y: (inspectorCombo.height - height) / 2
                                    text: "▾"
                                    color: Theme.textMuted
                                    font.pixelSize: Theme.fs(12)
                                }
                                delegate: ItemDelegate {
                                    id: inspItem
                                    required property var modelData
                                    required property int index
                                    width: inspectorCombo.width
                                    height: 30
                                    highlighted: inspectorCombo.highlightedIndex === index
                                    contentItem: Text {
                                        text: (inspItem.modelData && typeof inspItem.modelData === "object")
                                              ? String(inspItem.modelData["text"] ?? "")
                                              : String(inspItem.modelData ?? "")
                                        color: Theme.text
                                        font.pixelSize: Theme.fs(14)
                                        verticalAlignment: Text.AlignVCenter
                                        elide: Text.ElideRight
                                    }
                                    background: Rectangle {
                                        color: inspItem.highlighted ? Theme.hover : "transparent"
                                    }
                                }
                                popup: Popup {
                                    y: inspectorCombo.height + 2
                                    width: inspectorCombo.width
                                    padding: 1
                                    implicitHeight: Math.min(inspList.contentHeight + 2, 260)
                                    contentItem: ListView {
                                        id: inspList
                                        clip: true
                                        model: inspectorCombo.popup.visible ? inspectorCombo.delegateModel : null
                                        currentIndex: inspectorCombo.highlightedIndex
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
                                // Дата - только цифры и точки; суммы и пробег - число с двумя знаками; талон до 15 символов
                                maximumLength: fieldBox.fieldName === "Номер талона" ? 15
                                         : fieldBox.fieldName.indexOf("Дата") === 0 ? 10 : 11
                                validator: RegularExpressionValidator {
                                    regularExpression: fieldBox.fieldName === "Номер талона" ? /[^\u0000-\u001f]*/
                                                     : fieldBox.fieldName.indexOf("Дата") === 0 ? /[0-9.]{0,10}/
                                                     : /[0-9]{0,8}([.,][0-9]{0,2})?/
                                }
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