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
    property int ownerId: -1  // Автомобиль.id_Владельца; если > 0, показываются авто только этого владельца
    property string ownerName: ""

    // Поля редактора в порядке показа; имена совпадают со столбцами таблицы и ключами addRow/editCar.
    // «Владелец» не редактируется: он берётся из ВладельцыАвто / Юридическое_лицо
    readonly property var carFields: [
        "Гос. номер", "Марка", "Модель", "Тип ТС", "Цвет", "Год выпуска", "Руль",
        "Объём двигателя", "Мощность", "Номер двигателя", "VIN", "Дата постановки на учёт"
    ]
    readonly property var optionalFields: ["Тип ТС", "Цвет", "Руль", "Номер двигателя", "VIN"]
    readonly property var fieldHints: ({
        "Гос. номер": qsTr("например, А123ВС154"),
        "Год выпуска": qsTr("например, 2015"),
        "Объём двигателя": qsTr("например, 2.0"),
        "Дата постановки на учёт": qsTr("ДД.ММ.ГГГГ")
    })

    readonly property int headerHeight: 35
    readonly property int rowHeight: 32
    readonly property int tableRadius: 8

    property string editorMode: ""
    property var editorFields: []
    property var editorId: null      // госномер изменяемой или удаляемой записи (ключа id у автомобиля нет)
    property string editorSummary: ""
    readonly property bool editorOpen: editorMode !== ""

    background: null

    // Инициализация контроллера: страница открывается и из меню (все автомобили),
    // и из «Владельцев» (ownerId > 0 - автомобили одного владельца)
    Component.onCompleted: {
        if (controller) {
            controller.setOwnerFilter(ownerId)   // запоминает фильтр и загружает список
            controller.loadBrands()
        } else {
            console.error("Не удалось загрузить CarsBackend из OWNERS.dll")
        }
    }

    // Ошибка при свёрнутом блоке: раскрываем его, иначе её не будет видно
    Connections {
        target: page.controller
        function onErrorOccurred() {
            if (page.controller.lastError !== "")
                queryPanel.expand()
        }
    }

    Shortcut {
        sequence: "F5"
        enabled: page.visible
        onActivated: if (page.controller) page.controller.loadData()
    }

    function selectedRow() {
        return dataTable.selectedRow
    }

    function modelValue(row, name) {
        const v = controller.model.value(row, name)
        return v === undefined ? null : v
    }

    // Случайная строка заданной длины: чтобы уникальные поля не повторялись
    function randomChars(alphabet, length) {
        let s = ""
        for (let i = 0; i < length; ++i)
            s += alphabet.charAt(Math.floor(Math.random() * alphabet.length))
        return s
    }

    // Значения по умолчанию для новой записи
    function defaultValues() {
        const digits = "0123456789"
        const letters = "АВЕКМНОРСТУХ"
        const vin = "ABCDEFGHJKLMNPRSTUVWXYZ0123456789"
        // Марка и модель должны быть в справочниках: берём пару из первой строки таблицы
        const brand = controller.model.rowCount() > 0 ? modelValue(0, "Марка") : null
        const model = controller.model.rowCount() > 0 ? modelValue(0, "Модель") : null
        const hasPair = !!brand && !!model
        return {
            "Гос. номер": randomChars(letters, 1) + randomChars(digits, 3) + randomChars(letters, 2) + "154",
            "Марка": hasPair ? String(brand) : "Toyota",
            "Модель": hasPair ? String(model) : "Camry",
            // тип, цвет и руль - как в первой строке (значения, которые БД уже принимает)
            "Тип ТС": String((controller.model.rowCount() > 0 ? modelValue(0, "Тип ТС") : null) ?? ""),
            "Цвет": String((controller.model.rowCount() > 0 ? modelValue(0, "Цвет") : null) ?? ""),
            "Руль": String((controller.model.rowCount() > 0 ? modelValue(0, "Руль") : null) ?? ""),
            "Год выпуска": "2018",
            "Объём двигателя": "2.0",
            "Мощность": "150",
            "Номер двигателя": randomChars(digits, 10),
            "VIN": randomChars(vin, 17),
            "Дата постановки на учёт": Qt.formatDate(new Date(), "dd.MM.yyyy")
        }
    }

    function openEditor(mode) {
        if (!controller)
            return
        const row = mode !== "add" ? selectedRow() : -1
        if (mode !== "add" && row < 0)
            return

        // Ключ автомобиля - госномер
        let plate = null
        if (row >= 0) {
            plate = modelValue(row, "Гос. номер")
            if (plate === null || String(plate).trim() === "")
                return                   // без госномера запись не определить
            plate = String(plate)
        }

        // Поля редактора заполняются данными выделенной строки (в том числе скрытыми столбцами)
        const fields = []
        const defaults = mode === "add" ? defaultValues() : ({})
        for (const name of carFields) {
            const value = row >= 0 ? String(modelValue(row, name) ?? "") : (defaults[name] ?? "")
            fields.push({ name: name, value: value, optional: optionalFields.indexOf(name) >= 0 })
        }

        // Подтверждение удаления: все видимые столбцы строки
        const lines = []
        if (mode === "delete") {
            for (let c = 0; c < dataTable.columnCount; ++c)
                lines.push(dataTable.headerName(c) + ": " + String(dataTable.cellValue(row, c) ?? ""))
        }

        editorFields = mode === "delete" ? [] : fields
        editorSummary = lines.join("\n")
        editorId = plate
        editorMode = mode
    }

    function closeEditor() {
        editorMode = ""
    }

    function saveEditor() {
        if (!editorOpen || !controller)
            return
        if (editorMode === "delete") {
            controller.removeCar(editorId)
            closeEditor()
            return
        }
        const values = overlay.contentItem ? overlay.contentItem.collect() : null
        if (!values)
            return
        if (editorMode === "add")
            controller.addRow(values)
        else
            controller.editCar(editorId, values)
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

        // Страница открыта из «Владельцев»: название владельца и возврат к списку владельцев
        RowLayout {
            id: ownerHeader
            visible: page.ownerId > 0
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: visible ? 36 : 0
            spacing: 12

            PanelButton {
                text: qsTr("← Назад")
                accent: Theme.panel
                textColor: Theme.text
                Layout.fillWidth: false
                Layout.preferredWidth: 100
                Layout.preferredHeight: 28
                onClicked: if (page.StackView.view) page.StackView.view.pop()
            }
            Text {
                text: qsTr("Автомобили: %1").arg(page.ownerName)
                textFormat: Text.PlainText
                color: Theme.text
                font.pixelSize: Theme.fs(16)
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }

        DateTable {
            id: dataTable
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: ownerHeader.bottom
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
                        text: qsTr("Удалить запись?")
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
                            readonly property bool optional: modelData.optional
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
                                font.pixelSize: Theme.fs(13)
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                            TextField {
                                id: input
                                Layout.fillWidth: true
                                Layout.preferredHeight: 32
                                text: fieldBox.modelData.value
                                placeholderText: page.fieldHints[fieldBox.fieldName] ?? ""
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