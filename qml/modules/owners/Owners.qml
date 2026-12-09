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
        "Дата_выдачи": qsTr("ДД.ММ.ГГГГ"),
        "Серия_паспорта": qsTr("4 цифры"),
        "Номер_паспорта": qsTr("6 цифр"),
        "Телефон": "+79991234567",
        "Код_ОК_028_2012": qsTr("8-10 цифр"),
        "Аббревиатура": qsTr("ООО, АО, ПАО, ИП, ЗАО, ОАО"),
        "Номер_дома": qsTr("например, 25А")
    })


    // Ограничения ввода в полях редактора (повторяют ограничения БД; точную проверку делает
    // модуль перед записью, здесь - только чтобы нельзя было набрать заведомо лишнее)
    readonly property var fieldMaxLength: ({
        "Фамилия": 50,
        "Имя": 50,
        "Отчество": 50,
        "Фамилия_руководителя": 50,
        "Имя_руководителя": 50,
        "Отчество_руководителя": 50,
        "Название_организации": 200,
        "Кем_выдан": 200,
        "Серия_паспорта": 4,
        "Номер_паспорта": 6,
        "Код_ОК_028_2012": 10,
        "Аббревиатура": 10,
        "Телефон": 20,
        "Номер_дома": 10,
        "Дата_выдачи": 10
    })
    readonly property var fieldPatterns: ({
        "Серия_паспорта": /[0-9]{0,4}/,
        "Номер_паспорта": /[0-9]{0,6}/,
        "Код_ОК_028_2012": /[0-9]{0,10}/,
        "Телефон": /[+0-9 ()\\-]{0,20}/,
        "Номер_дома": /[0-9]{0,9}[а-яА-Я]?/,
        "Дата_выдачи": /[0-9.]{0,10}/
    })

    // Редактор записи (добавление и изменение)
    property string editorMode: ""   // "" - закрыт, "add", "edit" или "delete"
    property var editorFields: []    // [{ name, value, optional }]
    property var editorId: null      // id изменяемой или удаляемой записи
    property var editorHidden: ({})  // скрытые ключи изменяемой записи: { id_Города, id_Улицы }
    property var editorOriginal: ({}) // значения полей до правки (чтобы понять, менялся ли Город/Улица)
    property string editorSummary: "" // значения удаляемой записи для подтверждения
    readonly property bool editorOpen: editorMode !== ""

    // Карточка ВУ (только физлица)
    property string licenseMode: ""      // "" - закрыта, "view" - данные ВУ, "empty" - ВУ нет, "create" - ввод нового ВУ
    property bool licenseWaiting: false  // ждём ответ loadLicenses после нажатия «ВУ»
    property bool licenseEditing: false  // поля «значение» разблокированы для правки
    property bool licenseAdding: false   // показан выбор новой категории
    property int licensePersonId: -1
    property string licensePersonName: ""
    property var licenseData: ({})       // { id, number, date, categories: [] } первого ВУ лица
    property var categoryNames: []       // названия всех категорий из справочника
    readonly property bool licenseOpen: licenseMode !== ""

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
    // Случайная строка заданной длины: чтобы уникальные поля не повторялись
    function randomChars(alphabet, length) {
        let s = ""
        for (let i = 0; i < length; ++i)
            s += alphabet.charAt(Math.floor(Math.random() * alphabet.length))
        return s
    }

    // Значения по умолчанию для новой записи (физлицо и юрлицо)
    function defaultValues() {
        const digits = "0123456789"
        // Город и улица должны быть в справочниках: берём из первой строки таблицы
        const first = name => String((controller.model.rowCount() > 0 ? modelValue(0, name) : null) ?? "")
        return {
            "Фамилия": "Иванов",
            "Имя": "Иван",
            "Отчество": "Иванович",
            "Серия_паспорта": randomChars(digits, 4),
            "Номер_паспорта": randomChars(digits, 6),
            "Кем_выдан": "ГУ МВД России по Новосибирской области",
            "Дата_выдачи": "15.03.2020",
            "Телефон": "+7913" + randomChars(digits, 7),
            "Город": first("Город"),
            "Улица": first("Улица"),
            "Номер_дома": "25",
            "Название_организации": "Ромашка " + randomChars(digits, 4),
            "Аббревиатура": "ООО",
            "Код_ОК_028_2012": randomChars(digits, 8),
            "Фамилия_руководителя": "Петров",
            "Имя_руководителя": "Пётр",
            "Отчество_руководителя": "Петрович"
        }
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
                return                   // без id запись не определить
        }

        const names = isPerson ? personFields : companyFields
        const fields = []
        const original = {}
        const defaults = mode === "add" ? defaultValues() : ({})
        for (const name of names) {
            const value = row >= 0 ? String(modelValue(row, name) ?? "") : (defaults[name] ?? "")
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

    // ---------- карточка ВУ ----------
    function splitCategories(text) {
        const parts = String(text).split(",")
        const result = []
        for (const part of parts) {
            const t = part.trim()
            if (t !== "")
                result.push(t)
        }
        return result
    }

    function refreshCategoryNames() {
        const result = []
        const m = controller ? controller.categoriesModel : null
        if (m) {
            for (let i = 0; i < m.rowCount(); ++i)
                result.push(String(m.value(i, "Название")))
        }
        categoryNames = result
    }

    // Кнопка «ВУ»: загружаем удостоверения выделенного лица, плашка откроется по ответу
    function openLicense() {
        const row = selectedRow()
        if (!controller || !isPerson || row < 0)
            return
        const id = modelValue(row, "id")
        if (id === null)
            return
        licensePersonId = Number(id)
        const parts = [modelValue(row, "Фамилия"), modelValue(row, "Имя"), modelValue(row, "Отчество")]
        licensePersonName = parts.filter(p => p !== null && String(p).trim() !== "").join(" ")
        licenseEditing = false
        licenseAdding = false
        licenseWaiting = true
        controller.loadLicenses(licensePersonId)
    }

    function closeLicense() {
        licenseMode = ""
        licenseWaiting = false
        licenseEditing = false
        licenseAdding = false
        if (controller && isPerson)
            controller.clearLicenses()
    }

    // Ответ loadLicenses: показываем данные ВУ или предупреждение, что ВУ нет
    function applyLicenses() {
        const m = controller.licenseModel
        if (m.rowCount() > 0) {
            licenseData = {
                id: Number(m.value(0, "id")),
                number: String(m.value(0, "Номер_ВУ") ?? ""),
                date: String(m.value(0, "Дата_выдачи") ?? ""),
                categories: splitCategories(m.value(0, "Категории") ?? "")
            }
            licenseMode = "view"
        } else {
            if (!licenseWaiting && licenseMode === "create")
                return                   // старый ответ, пока вводится новое ВУ
            licenseData = ({})
            licenseMode = "empty"
        }
        licenseWaiting = false
        licenseEditing = false
        licenseAdding = false
        refreshCategoryNames()
    }

    // menu_id пункта меню с func_name === funcName (или -1)
    function findMenuId(nodes, funcName) {
        for (const node of nodes) {
            if (node.func_name === funcName)
                return Number(node.menu_id)
            const inner = findMenuId(node.childrens || [], funcName)
            if (inner >= 0)
                return inner
        }
        return -1
    }

    // Кнопка «Автомобили»: страница автомобилей выделенного владельца
    function openCars() {
        const row = selectedRow()
        if (!controller || row < 0)
            return

        // Автомобиль ссылается на Владельца, а не на строку этой таблицы (Физическое_лицо.id /
        // Юридическое_лицо.id): берём скрытый ключ id_Владельца
        const ownerId = modelValue(row, "id_Владельца")
        if (ownerId === null) {
            errorText.text = qsTr("● Ошибка: у выбранной записи нет владельца")
            return
        }
        const ownerName = isPerson
            ? [modelValue(row, "Фамилия"), modelValue(row, "Имя"), modelValue(row, "Отчество")]
                  .filter(p => p !== null && String(p).trim() !== "").join(" ")
            : String(modelValue(row, "Название_организации") ?? "")

        // Права на автомобили - от пункта меню «Автомобили»; без пункта (menu_id < 0)
        // LibsLoader выдал бы полные права, поэтому такой случай отсекаем
        const carsMenuId = findMenuId(Authorization.menuTree, "Cars")
        if (carsMenuId < 0 || !Authorization.haveRightsToModule(carsMenuId, 1)) {
            errorText.text = qsTr("● Ошибка: нет доступа к модулю «Автомобили»")
            return
        }

        // OWNERS уже загружена (мы на странице владельцев); имя без .dll LibsLoader понимает
        if (!LibsLoader.loadModule("OWNERS")) {
            errorText.text = qsTr("● Ошибка: %1").arg(LibsLoader.error)
            return
        }
        const lib = LibsLoader.runModuleFunction("OWNERS", "Cars", carsMenuId)
        if (!lib) {
            errorText.text = qsTr("● Ошибка: %1").arg(LibsLoader.error)
            return
        }
        errorText.text = ""
        // Путь - от General.qml (как у остальных страниц), а не от этого файла
        generalStack.push("CarsPage.qml", {
                              controller: lib,
                              ownerId: Number(ownerId),
                              ownerName: ownerName
                          })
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

    // Сигналы карточки ВУ есть только у физлиц, у юрлиц цели нет
    Connections {
        target: page.isPerson ? page.controller : null
        function onLicensesLoaded() {
            if (page.licenseWaiting || page.licenseOpen)
                page.applyLicenses()
        }
        function onLicenseErrorChanged() {
            // ошибка при открытии: плашка не появится, текст виден в поле ответа
            if (page.licenseWaiting && page.controller.licenseError !== "") {
                page.licenseWaiting = false
                queryPanel.expand()
            }
        }
    }
    Connections {
        target: page.isPerson ? page.controller.categoriesModel : null
        function onModelReset() { page.refreshCategoryNames() }
    }

    Shortcut {
        sequence: "Esc"
        enabled: page.editorOpen
        onActivated: page.closeEditor()
    }
    Shortcut {
        sequence: "Esc"
        enabled: page.licenseOpen
        onActivated: {
            if (page.licenseAdding)
                page.licenseAdding = false
            else
                page.closeLicense()
        }
    }

    Item {
        id: content
        anchors.fill: parent
        anchors.margins: Theme.pageMargin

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
            errorMessage: !page.controller ? ""
                : page.controller.lastError !== "" ? page.controller.lastError
                : (page.isPerson && !page.licenseOpen ? page.controller.licenseError : "")
            buttonsWidth: Math.max(200, page.width * 0.2)
            // кнопок больше, чем в справочнике: 8 + 8 полей отступа, 28 - кнопка, 4 - зазор
            minPanelHeight: Math.max(144, 16 + page.buttonCount * 28 + Math.max(0, page.buttonCount - 1) * 4)
            onRunRequested: page.runUserQuery()

            // Кнопки без права не показываются и не занимают места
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
                        text: qsTr("Автомобили")
                        visible: page.controller ? page.controller.canSelect : false
                        enabled: dataTable.hasSelection
                        onClicked: page.openCars()
                    }
                    PanelButton {
                        text: qsTr("ВУ")
                        // только у физических лиц
                        visible: page.isPerson && (page.controller ? page.controller.canSelect : false)
                        enabled: dataTable.hasSelection
                        onClicked: page.openLicense()
                    }
                    Item { Layout.fillHeight: true } // прижимает «Выполнить» вниз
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
                                maximumLength: page.fieldMaxLength[fieldBox.fieldName] ?? 200
                                validator: RegularExpressionValidator {
                                    regularExpression: page.fieldPatterns[fieldBox.fieldName] ?? /[^\u0000-\u001f]*/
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

    // --- КАРТОЧКА ВУ (физлица): поверх всего модуля ---
    EditorOverlay {
        id: licenseOverlay
        anchors.fill: parent
        open: page.licenseOpen
        onCancelRequested: page.closeLicense()

        content: Component {
            ColumnLayout {
                id: card
                spacing: 14

                readonly property bool isCreate: page.licenseMode === "create"
                readonly property bool isView: page.licenseMode === "view"
                readonly property bool isEmpty: page.licenseMode === "empty"
                property var selectedCats: []

                // значения полей из данных ВУ (при открытии, после загрузки и отмене правки)
                function reset() {
                    // при создании ВУ поля заполняются значениями по умолчанию
                    const creating = page.licenseMode === "create"
                    numberInput.text = isView ? (page.licenseData.number ?? "")
                                     : creating ? "54АА" + page.randomChars("0123456789", 6) : ""
                    dateInput.text = isView ? (page.licenseData.date ?? "")
                                   : creating ? Qt.formatDate(new Date(), "dd.MM.yyyy") : ""
                    const names = page.categoryNames
                    selectedCats = creating && names.length > 0
                                 ? [names.indexOf("B") >= 0 ? "B" : names[0]] : []
                }
                Component.onCompleted: reset()
                Connections {
                    target: page
                    function onLicenseDataChanged() { card.reset() }
                    function onLicenseModeChanged() { card.reset() }
                }

                function toggleCategory(name) {
                    const list = selectedCats.slice()
                    const i = list.indexOf(name)
                    if (i >= 0)
                        list.splice(i, 1)
                    else
                        list.push(name)
                    selectedCats = list
                }

                readonly property bool createReady: numberInput.text.trim() !== ""
                    && dateInput.text.trim() !== "" && selectedCats.length > 0

                Text {
                    text: card.isCreate ? qsTr("Новое водительское удостоверение") : qsTr("Водительское удостоверение")
                    color: Theme.text
                    font.pixelSize: Theme.fs(16)
                    Layout.fillWidth: true
                }
                Text {
                    text: page.licensePersonName
                    textFormat: Text.PlainText
                    color: Theme.textMuted
                    font.pixelSize: Theme.fs(13)
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                    Layout.maximumWidth: 400
                }

                // ВУ нет: предупреждение без данных
                Text {
                    visible: card.isEmpty
                    text: qsTr("У этого лица нет водительского удостоверения.")
                    color: Theme.warning
                    font.pixelSize: Theme.fs(14)
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                    Layout.preferredWidth: 380
                    Layout.maximumWidth: 380
                }

                // Название -> значение: слева названия, справа значения
                RowLayout {
                    visible: !card.isEmpty
                    spacing: 16
                    Layout.alignment: Qt.AlignTop

                    ColumnLayout {
                        spacing: 10
                        Layout.alignment: Qt.AlignTop

                        Text {
                            text: qsTr("Номер ВУ")
                            color: Theme.text
                            font.pixelSize: Theme.fs(13)
                            Layout.preferredHeight: 32
                            verticalAlignment: Text.AlignVCenter
                        }
                        Text {
                            text: qsTr("Дата выдачи")
                            color: Theme.text
                            font.pixelSize: Theme.fs(13)
                            Layout.preferredHeight: 32
                            verticalAlignment: Text.AlignVCenter
                        }
                        Text {
                            text: qsTr("Категории")
                            color: Theme.text
                            font.pixelSize: Theme.fs(13)
                            Layout.preferredHeight: 32
                            Layout.alignment: Qt.AlignTop
                            verticalAlignment: Text.AlignVCenter
                        }
                    }

                    ColumnLayout {
                        spacing: 10
                        Layout.alignment: Qt.AlignTop
                        Layout.preferredWidth: 280

                        TextField {
                            id: numberInput
                            Layout.fillWidth: true
                            Layout.preferredHeight: 32
                            readOnly: card.isView && !page.licenseEditing
                            placeholderText: qsTr("например, 54АА123456")
                            maximumLength: 12
                            validator: RegularExpressionValidator { regularExpression: /[0-9А-Яа-яA-Za-z ]{0,12}/ }
                            placeholderTextColor: Theme.textDisabled
                            color: readOnly ? Theme.textDisabled : Theme.text
                            selectionColor: Theme.accent
                            selectByMouse: true
                            font.pixelSize: Theme.fs(14)
                            leftPadding: 10
                            rightPadding: 10
                            verticalAlignment: TextInput.AlignVCenter
                            background: Rectangle {
                                radius: Theme.radiusControl
                                color: numberInput.readOnly ? Theme.workspace : Theme.inputBg
                                border.width: 1
                                border.color: numberInput.activeFocus ? Theme.accent : Theme.border
                            }
                        }
                        TextField {
                            id: dateInput
                            Layout.fillWidth: true
                            Layout.preferredHeight: 32
                            readOnly: card.isView && !page.licenseEditing
                            placeholderText: qsTr("ДД.ММ.ГГГГ")
                            maximumLength: 10
                            validator: RegularExpressionValidator { regularExpression: /[0-9.]{0,10}/ }
                            placeholderTextColor: Theme.textDisabled
                            color: readOnly ? Theme.textDisabled : Theme.text
                            selectionColor: Theme.accent
                            selectByMouse: true
                            font.pixelSize: Theme.fs(14)
                            leftPadding: 10
                            rightPadding: 10
                            verticalAlignment: TextInput.AlignVCenter
                            background: Rectangle {
                                radius: Theme.radiusControl
                                color: dateInput.readOnly ? Theme.workspace : Theme.inputBg
                                border.width: 1
                                border.color: dateInput.activeFocus ? Theme.accent : Theme.border
                            }
                        }

                        // Категории: просмотр - метки открытых категорий; создание - метки для выбора
                        Flow {
                            Layout.preferredWidth: 280
                            Layout.preferredHeight: Math.max(32, implicitHeight)
                            width: 280
                            spacing: 6
                            topPadding: 3

                            Repeater {
                                model: card.isCreate ? page.categoryNames : (page.licenseData.categories ?? [])

                                delegate: Rectangle {
                                    id: chip
                                    required property string modelData
                                    readonly property bool picked: card.isCreate && card.selectedCats.indexOf(modelData) >= 0
                                    width: chipText.implicitWidth + 20
                                    height: 26
                                    radius: 13
                                    color: card.isCreate ? (picked ? Theme.accent : Theme.panel) : Theme.accent
                                    border.width: 1
                                    border.color: card.isCreate && !picked ? Theme.borderStrong : Theme.accent

                                    Text {
                                        id: chipText
                                        anchors.centerIn: parent
                                        text: chip.modelData
                                        color: "#ffffff"
                                        font.pixelSize: Theme.fs(13)
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        enabled: card.isCreate
                                        cursorShape: card.isCreate ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: card.toggleCategory(chip.modelData)
                                    }
                                }
                            }
                        }
                    }
                }

                // Новая категория: выбор из ещё не открытых
                ColumnLayout {
                    visible: card.isView && page.licenseAdding
                    spacing: 6
                    Layout.fillWidth: true

                    Text {
                        text: qsTr("Выберите категорию для добавления:")
                        color: Theme.text
                        font.pixelSize: Theme.fs(13)
                    }
                    Flow {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 380
                        Layout.maximumWidth: 380
                        spacing: 6

                        Repeater {
                            model: page.categoryNames.filter(n => (page.licenseData.categories ?? []).indexOf(n) < 0)

                            delegate: Rectangle {
                                id: addChip
                                required property string modelData
                                width: addText.implicitWidth + 20
                                height: 26
                                radius: 13
                                color: addMouse.containsMouse ? Theme.hover : Theme.panel
                                border.width: 1
                                border.color: Theme.borderStrong

                                Text {
                                    id: addText
                                    anchors.centerIn: parent
                                    text: "+ " + addChip.modelData
                                    color: "#ffffff"
                                    font.pixelSize: Theme.fs(13)
                                }
                                MouseArea {
                                    id: addMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        page.licenseAdding = false
                                        page.controller.addLicenseCategory(page.licenseData.id, addChip.modelData)
                                    }
                                }
                            }
                        }
                    }
                    Text {
                        visible: page.categoryNames.filter(n => (page.licenseData.categories ?? []).indexOf(n) < 0).length === 0
                        text: qsTr("Все категории из справочника уже открыты.")
                        color: Theme.textMuted
                        font.pixelSize: Theme.fs(13)
                    }
                }

                // Ошибка последней операции с ВУ
                Text {
                    visible: page.controller ? page.controller.licenseError !== "" : false
                    text: page.controller ? page.controller.licenseError : ""
                    color: Theme.danger
                    font.pixelSize: Theme.fs(13)
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                    Layout.preferredWidth: 380
                    Layout.maximumWidth: 380
                }

                // Кнопки: набор зависит от режима и прав пользователя
                RowLayout {
                    Layout.alignment: Qt.AlignRight
                    spacing: 8

                    // просмотр
                    PanelButton {
                        visible: card.isView && page.controller.canEdit
                        text: page.licenseEditing ? qsTr("Отменить правку") : qsTr("Изменить")
                        Layout.fillWidth: false
                        Layout.preferredWidth: 130
                        Layout.preferredHeight: 32
                        onClicked: {
                            if (page.licenseEditing)
                                card.reset()
                            page.licenseEditing = !page.licenseEditing
                        }
                    }
                    PanelButton {
                        visible: card.isView && page.controller.canEdit
                        text: qsTr("Сохранить")
                        accent: Theme.accent
                        Layout.fillWidth: false
                        Layout.preferredWidth: 100
                        Layout.preferredHeight: 32
                        enabled: page.licenseEditing && numberInput.text.trim() !== "" && dateInput.text.trim() !== ""
                        // меняются только данные ВУ; категории - отдельной кнопкой
                        onClicked: page.controller.editLicense(page.licenseData.id, {
                            "Номер_ВУ": numberInput.text.trim(),
                            "Дата_выдачи": dateInput.text.trim()
                        })
                    }
                    PanelButton {
                        visible: card.isView && page.controller.canAdd
                        text: qsTr("Новая категория")
                        Layout.fillWidth: false
                        Layout.preferredWidth: 140
                        Layout.preferredHeight: 32
                        enabled: !page.licenseEditing
                        onClicked: {
                            page.refreshCategoryNames()
                            page.licenseAdding = !page.licenseAdding
                        }
                    }

                    // ВУ нет
                    PanelButton {
                        visible: card.isEmpty && page.controller.canAdd
                        text: qsTr("Создать ВУ")
                        accent: Theme.accent
                        Layout.fillWidth: false
                        Layout.preferredWidth: 120
                        Layout.preferredHeight: 32
                        onClicked: {
                            page.refreshCategoryNames()
                            page.licenseMode = "create"
                        }
                    }

                    // создание
                    PanelButton {
                        visible: card.isCreate
                        text: qsTr("Создать")
                        accent: Theme.accent
                        Layout.fillWidth: false
                        Layout.preferredWidth: 100
                        Layout.preferredHeight: 32
                        enabled: card.createReady
                        onClicked: page.controller.addLicense(page.licensePersonId, {
                            "Номер_ВУ": numberInput.text.trim(),
                            "Дата_выдачи": dateInput.text.trim(),
                            "Категории": card.selectedCats
                        })
                    }

                    PanelButton {
                        text: card.isView ? qsTr("Закрыть") : qsTr("Отмена")
                        accent: Theme.panel
                        textColor: Theme.text
                        Layout.fillWidth: false
                        Layout.preferredWidth: 100
                        Layout.preferredHeight: 32
                        onClicked: page.closeLicense()
                    }
                }
            }
        }
    }
}