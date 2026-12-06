import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQml.Models
import Gai

// Страница владельцев (Owners.dll): физические и юридические лица.
// Устроена как DictionaryPage: сверху таблица, снизу блок кнопок CRUD и SQL-запрос.
// Вид страницы определяет controller (IOwnerBackend):
//   - у физических лиц есть licenseModel - для них показывается кнопка «ВУ»;
//   - у юридических лиц licenseModel нет - кнопки «ВУ» нет.
// В таблице вместо внешних ключей - названия (Город, Улица), сами ключи лежат в скрытых
// столбцах модели (id_Города, id_Улицы, id_Владельца) и берутся через model.value(row, ...).
Page {
    id: page
    property var controller

    readonly property int headerHeight: 35
    readonly property int rowHeight: 32
    readonly property int tableRadius: 8

    // Физическое лицо (есть ВУ) или юридическое
    readonly property bool isPerson: controller ? controller.licenseModel !== undefined : false

    // Поля редактора в порядке показа; имена совпадают со столбцами таблицы и ключами addRow/editRow
    readonly property var personFields: [
        "Фамилия", "Имя", "Отчество", "Серия_паспорта", "Номер_паспорта", "Кем_выдан",
        "Дата_выдачи", "Телефон", "Город", "Улица", "Номер_дома"
    ]
    readonly property var companyFields: [
        "Название_организации", "Аббревиатура", "Код_ОК_028_2012", "Телефон", "Город", "Улица",
        "Номер_дома", "Фамилия_руководителя", "Имя_руководителя", "Отчество_руководителя"
    ]
    // Поля, которые можно оставить пустыми (в БД допускают NULL)
    readonly property var optionalFields: ["Отчество", "Телефон", "Отчество_руководителя", "Город", "Улица"]

    // Подсказки в полях редактора
    readonly property var fieldHints: ({
        "Дата_выдачи": "ДД.ММ.ГГГГ",
        "Серия_паспорта": "4 цифры",
        "Номер_паспорта": "6 цифр",
        "Телефон": "+79991234567",
        "Код_ОК_028_2012": "8-10 цифр",
        "Аббревиатура": "ООО, АО, ПАО, ИП, ЗАО, ОАО",
        "Номер_дома": "например, 25А"
    })

    // Редактор записи (добавление и изменение)
    property string editorMode: ""   // "" - закрыт, "add", "edit" или "delete"
    property var editorFields: []    // [{ name, value, optional }]
    property var editorId: null      // id изменяемой или удаляемой записи
    property var editorHidden: ({})  // скрытые ключи изменяемой записи: { id_Города, id_Улицы }
    property var editorOriginal: ({}) // значения полей до правки (чтобы понять, менялся ли Город/Улица)
    property string editorSummary: "" // значения удаляемой записи для подтверждения
    readonly property bool editorOpen: editorMode !== ""

    // Число видимых кнопок нижнего блока: от него зависит минимальная высота блока
    readonly property int buttonCount: {
        if (!controller)
            return 0
        let n = 0
        if (controller.canAdd) ++n
        if (controller.canDelete) ++n
        if (controller.canEdit) ++n
        if (controller.canSelect) n += isPerson ? 3 : 2   // «Автомобили», [«ВУ»], «Выполнить SQL-запрос»
        return n
    }

    background: null // прозрачно: виден узор рабочей области

    Shortcut {
        sequence: "F5"
        enabled: page.visible // иначе скрытые старые страницы тоже ловят F5
        onActivated: if (page.controller) page.controller.loadData()
    }

    Component.onCompleted: {
        if (controller) controller.loadData()
    }

    // Выделенная в таблице строка или -1
    function selectedRow() {
        return dataTable.selectedRow
    }

    // Значение из модели по имени столбца (в том числе скрытого) или null
    function modelValue(row, name) {
        const v = controller.model.value(row, name)
        return v === undefined ? null : v
    }

    // Открывает панель. Режимы: "add", "edit" и "delete" (подтверждение).
    // Поля редактора фиксированы для вида владельца; при изменении они заполняются
    // данными выделенной строки, а скрытые внешние ключи запоминаются отдельно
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
                return                   // без id запись не определить
        }

        const names = isPerson ? personFields : companyFields
        const fields = []
        const original = {}
        for (const name of names) {
            const value = row >= 0 ? String(modelValue(row, name) ?? "") : ""
            original[name] = value
            fields.push({ name: name, value: value, optional: optionalFields.indexOf(name) >= 0 })
        }

        const lines = []
        if (mode === "delete") {
            for (let c = 0; c < dataTable.columnCount; ++c)
                lines.push(dataTable.headerName(c) + ": " + String(dataTable.cellValue(row, c) ?? ""))
        }

        editorFields = mode === "delete" ? [] : fields
        editorOriginal = original
        editorHidden = row >= 0 ? {
            id_Города: modelValue(row, "id_Города"),
            id_Улицы: modelValue(row, "id_Улицы")
        } : ({})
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
        const values = overlay.contentItem ? overlay.contentItem.collect() : null
        if (!values)
            return
        if (editorMode === "add") {
            controller.addRow(values)
        } else {
            // Город/Улица без правки: передаём сохранённый скрытый ключ (id приоритетнее названия),
            // иначе dll найдёт id по введённому названию
            const pairs = [["Город", "id_Города"], ["Улица", "id_Улицы"]]
            for (const pair of pairs) {
                const hidden = editorHidden[pair[1]]
                if (hidden !== null && hidden !== undefined && values[pair[0]] === editorOriginal[pair[0]])
                    values[pair[1]] = hidden
            }
            controller.editRow(editorId, values)
        }
        closeEditor()
    }

    // Отправляет текст из поля запроса. Таблицу обновляет сама dll
    function runUserQuery() {
        if (controller)
            controller.executeUserQuery(queryPanel.sqlText)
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
        sequence: "Esc"
        enabled: page.editorOpen
        onActivated: page.closeEditor()
    }

    Item {
        id: content
        anchors.fill: parent
        anchors.margins: 8

        // Таблица: занимает всё место над блоком и подстраивается под его высоту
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

        // Нижний блок: кнопки, SQL-запрос, ответ
        QueryPanel {
            id: queryPanel
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            errorMessage: page.controller ? page.controller.lastError : ""
            buttonsWidth: Math.max(200, page.width * 0.2)
            // кнопок больше, чем в справочнике: 8 + 8 полей отступа, 28 - кнопка, 4 - зазор
            minPanelHeight: Math.max(144, 16 + page.buttonCount * 28 + Math.max(0, page.buttonCount - 1) * 4)
            onRunRequested: page.runUserQuery()

            // Кнопки без права не показываются и не занимают места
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
                    PanelButton {
                        text: "Автомобили"
                        visible: page.controller ? page.controller.canSelect : false
                        enabled: dataTable.hasSelection
                        // TODO: показать автомобили выбранного лица (controller.loadCars(id))
                        onClicked: {}
                    }
                    PanelButton {
                        text: "ВУ"
                        // только у физических лиц
                        visible: page.isPerson && (page.controller ? page.controller.canSelect : false)
                        enabled: dataTable.hasSelection
                        // TODO: карточка водительского удостоверения (controller.loadLicenses(id))
                        onClicked: {}
                    }
                    Item { Layout.fillHeight: true } // прижимает «Выполнить» вниз
                    PanelButton {
                        text: "Выполнить SQL-запрос"
                        accent: "#0e639c"
                        visible: page.controller ? page.controller.canSelect : false
                        onClicked: page.runUserQuery()
                    }
                }
            }
        }
    }

    // --- РЕДАКТОР ЗАПИСИ: поверх всего модуля ---
    EditorOverlay {
        id: overlay
        anchors.fill: parent
        open: page.editorOpen
        onCancelRequested: page.closeEditor()

        content: Component {
            ColumnLayout {
                id: form
                spacing: 16

                // значения полей или null, если не заполнено обязательное поле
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

                // Подтверждение удаления: вопрос и значения записи
                ColumnLayout {
                    visible: page.editorMode === "delete"
                    Layout.fillWidth: true
                    Layout.minimumWidth: 140
                    Layout.preferredWidth: 300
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
                        maximumLineCount: 12
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                // Поля записи: сетка из 1-3 столбцов в зависимости от ширины страницы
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
                                placeholderText: page.fieldHints[fieldBox.fieldName] ?? ""
                                placeholderTextColor: "#5a5a5a"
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
                }

                RowLayout {
                    Layout.alignment: Qt.AlignRight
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
