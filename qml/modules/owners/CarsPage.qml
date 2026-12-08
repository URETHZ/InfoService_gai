import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQml.Models
import Gai

// Страница автомобилей (CarsBackend из OWNERS.dll).
// Открывается через generalStack.push() из Owners.qml.
// Контроллер создаётся здесь через LibsLoader, т.к. это не пункт меню.
Page {
    id: page
    property var controller
    property int ownerId: -1  // если > 0, фильтр по владельцу
    property string ownerName: ""

    readonly property int headerHeight: 35
    readonly property int rowHeight: 32
    readonly property int tableRadius: 8

    property string editorMode: ""
    property var editorFields: []
    property var editorId: null
    property string editorSummary: ""
    readonly property bool editorOpen: editorMode !== ""

    background: null

    // Инициализация контроллера
    Component.onCompleted: {
        // OWNERS.dll уже загружена (мы в Owners.qml), вызываем фабрику Cars
        // menu_id = -1, т.к. это не пункт меню; права берём от владельца
        if (controller) {
            //controller.loadData(ownerId)
            //controller.loadBrands()
        } else {
            console.error("Не удалось загрузить CarsBackend из OWNERS.dll")
        }
    }

    Shortcut {
        sequence: "F5"
        enabled: page.visible
        onActivated: if (page.controller) page.controller.loadData(page.ownerId)
    }

    function selectedRow() {
        return dataTable.selectedRow
    }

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

        let idValue = null
        if (row >= 0) {
            idValue = modelValue(row, "id")
            if (idValue === null)
                return
        }

        const fields = []
        const lines = []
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
            return

        editorFields = mode === "delete" ? [] : fields
        editorSummary = lines.join("\n")
        editorId = idValue === null ? null : Number(idValue)
        editorMode = mode
    }

    function closeEditor() {
        editorMode = ""
    }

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
            onRunRequested: page.runUserQuery()

            buttons: Component {
                ColumnLayout {
                    spacing: 4

                    PanelButton {
                        text: "Добавить"
                        visible: page.controller ? page.controller.canAdd : false
                        onClicked: page.openEditor("add")
                    }
                    PanelButton {
                        text: "Удалить"
                        visible: page.controller ? page.controller.canDelete : false
                        enabled: dataTable.hasSelection
                        onClicked: page.openEditor("delete")
                    }
                    PanelButton {
                        text: "Изменить"
                        visible: page.controller ? page.controller.canEdit : false
                        enabled: dataTable.hasSelection
                        onClicked: page.openEditor("edit")
                    }
                    Item { Layout.fillHeight: true }
                    PanelButton {
                        text: "Выполнить SQL-запрос"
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
                spacing: 16

                function collect() {
                    const values = {}
                    for (let i = 0; i < editorRepeater.count; ++i) {
                        const item = editorRepeater.itemAt(i)
                        if (!item)
                            continue
                        const text = item.input.text.trim()
                        if (text === "" && !item.optional)
                            return null
                        values[item.fieldName] = text
                    }
                    return values
                }

                ColumnLayout {
                    visible: page.editorMode === "delete"
                    Layout.fillWidth: true
                    Layout.minimumWidth: 140
                    Layout.preferredWidth: 300
                    spacing: 6

                    Text {
                        text: "Удалить запись?"
                        color: Theme.text
                        font.pixelSize: 16
                        Layout.fillWidth: true
                    }
                    Text {
                        text: page.editorSummary
                        textFormat: Text.PlainText
                        color: Theme.textMuted
                        font.pixelSize: 13
                        wrapMode: Text.Wrap
                        maximumLineCount: 12
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                GridLayout {
                    visible: page.editorMode !== "delete"
                    Layout.fillWidth: true
                    columns: Math.max(1, Math.min(3, Math.floor((page.width - 96) / 232)))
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
                            readonly property bool optional: ["Тип ТС", "Цвет", "Руль", "Номер двигателя", "VIN"].indexOf(fieldName) >= 0
                            readonly property bool filled: input.text.trim() !== ""
                            property alias input: input

                            Layout.fillWidth: true
                            Layout.preferredWidth: 220
                            Layout.minimumWidth: 140
                            Layout.alignment: Qt.AlignTop
                            spacing: 4

                            Text {
                                text: fieldBox.fieldName.replace(/_/g, " ") + (fieldBox.optional ? "" : " *")
                                textFormat: Text.PlainText
                                color: Theme.text
                                font.pixelSize: 13
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                            TextField {
                                id: input
                                Layout.fillWidth: true
                                Layout.preferredHeight: 32
                                text: fieldBox.modelData.value
                                color: Theme.text
                                selectionColor: Theme.accent
                                selectByMouse: true
                                font.pixelSize: 14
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
                                Component.onCompleted: {
                                    if (fieldBox.index === 0) {
                                        forceActiveFocus()
                                        selectAll()
                                    }
                                }
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.alignment: Qt.AlignRight
                    spacing: 8

                    PanelButton {
                        text: page.editorMode === "delete" ? "Удалить" : "Сохранить"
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
                        text: "Отмена"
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