import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQml.Models
import Gai

// Страница автомобилей (CarsBackend из OWNERS.dll).
// Марка и Модель - каскад из справочников, Тип ТС и Руль - значения enum БД.
Page {
    id: page

    property var controller
    property int ownerId: -1
    property string ownerName: ""

    readonly property var carFields: [
        "Гос. номер", "Марка", "Модель", "Тип ТС", "Цвет", "Год выпуска", "Руль",
        "Объём двигателя", "Мощность", "Номер двигателя", "VIN", "Дата постановки на учёт"
    ]

    // Все поля формы в БД NOT NULL
    readonly property var optionalFields: []

    // Запасной список enum: используется, только если синглтон Enums недоступен
    readonly property var fallbackEnums: ({
        "Тип ТС": ["Легковой", "Грузовой", "Автобус", "Микроавтобус",
                   "Мотоцикл", "Трактор", "Прицеп", "Полуприцеп"],
        "Руль": ["правый", "левый"]
    })

    readonly property var fieldHints: ({
        "Гос. номер": qsTr("например, А123ВС154"),
        "Марка": qsTr("из справочника марок"),
        "Модель": qsTr("из справочника моделей"),
        "Год выпуска": qsTr("например, 2015"),
        "Объём двигателя": qsTr("например, 2.0"),
        "Мощность": qsTr("л.с., например 150"),
        "VIN": qsTr("16–17 символов, без I, O, Q"),
        "Дата постановки на учёт": qsTr("ДД.ММ.ГГГГ")
    })

    readonly property int headerHeight: 35
    readonly property int rowHeight: 32
    readonly property int tableRadius: 8

    property string editorMode: ""
    property var editorFields: []
    property var editorId: null
    property string editorSummary: ""

    readonly property bool editorOpen: editorMode !== ""

    // Каскад марка → модели
    property var brandRows: []
    property var modelRows: []
    property string pickedBrand: ""
    property string pickedModel: ""

    background: null

    Component.onCompleted: {
        if (!controller) {
            console.error("Не удалось загрузить CarsBackend из OWNERS.dll")
            return
        }
        console.log("Cars: Enums доступен =", enumsReady())
        controller.setOwnerFilter(ownerId)
        controller.loadBrands()
    }

    Connections {
        target: page.controller
        ignoreUnknownSignals: true

        function onErrorOccurred() {
            if (page.controller.lastError !== "")
                queryPanel.expand()
        }
        function onBrandsLoaded() { page.reloadBrands() }
        function onModelsLoaded() { page.reloadModels() }
    }

    Shortcut {
        sequence: "F5"
        enabled: page.visible
        onActivated: if (page.controller) page.controller.loadData()
    }

    // ---------- Значения для выпадающих списков ----------

    // Синглтон Enums может быть не зарегистрирован - тогда окно всё равно должно открыться
    function enumsReady() {
        return typeof Enums !== "undefined" && Enums && typeof Enums.options === "function"
    }

    function enumOptions(column) {
        if (enumsReady())
            return Enums.options(column)
        return fallbackEnums[column] ?? []
    }

    function dictRows(model) {
        const rows = []
        if (!model)
            return rows
        for (let r = 0; r < model.rowCount(); ++r)
            rows.push({ id: Number(model.value(r, "id") ?? 0),
                        name: String(model.value(r, "Название") ?? ""),
                        brandId: Number(model.value(r, "id_Марки") ?? 0) })
        return rows
    }

    function names(rows) {
        const list = []
        for (const r of rows)
            list.push(r.name)
        return list
    }

    function brandIdByName(name) {
        for (const r of brandRows)
            if (r.name === name)
                return r.id
        return -1
    }

    function modelIdByName(name) {
        for (const r of modelRows)
            if (r.name === name)
                return r.id
        return -1
    }

    // Пустой список означает: поле остаётся обычным вводом
    function optionsFor(fieldName) {
        if (fieldName === "Марка")
            return names(brandRows)
        if (fieldName === "Модель")
            return names(modelRows)
        return enumOptions(fieldName)
    }

    function reloadBrands() {
        brandRows = dictRows(controller ? controller.brandsModel : null)
        console.log("Cars: марок загружено", brandRows.length)
        if (editorOpen)
            ensureModels()
    }

    function reloadModels() {
        const rows = dictRows(controller ? controller.modelsModel : null)
        const bid = brandIdByName(pickedBrand)
        // защита от гонки: ответ по прежней марке не должен попасть в список
        modelRows = bid > 0 ? rows.filter(r => r.brandId === bid || r.brandId === 0) : rows
        const list = names(modelRows)
        if (list.length > 0 && list.indexOf(pickedModel) < 0)
            pickedModel = list[0]
    }

    function pickBrand(name) {
        const changed = (name !== pickedBrand)
        pickedBrand = name
        if (changed) {
            pickedModel = ""
            modelRows = []
        }
        const id = brandIdByName(name)
        if (controller && id > 0)
            controller.loadModels(id)
    }

    function ensureModels() {
        const list = names(brandRows)
        if (list.length === 0)
            return
        pickBrand(list.indexOf(pickedBrand) >= 0 ? pickedBrand : list[0])
    }

    // ---------- Функции страницы ----------

    function selectedRow() {
        return dataTable.selectedRow
    }

    function modelValue(row, name) {
        const v = controller.model.value(row, name)
        return v === undefined ? null : v
    }

    function randomChars(alphabet, length) {
        let s = ""
        for (let i = 0; i < length; ++i)
            s += alphabet.charAt(Math.floor(Math.random() * alphabet.length))
        return s
    }

    function defaultValues() {
        const digits = "0123456789"
        const letters = "АВЕКМНОРСТУХ"
        const vin = "ABCDEFGHJKLMNPRSTUVWXYZ0123456789"

        const brand = controller.model.rowCount() > 0 ? modelValue(0, "Марка") : null
        const model = controller.model.rowCount() > 0 ? modelValue(0, "Модель") : null
        const hasPair = !!brand && !!model
        const useDict = brandRows.length > 0   // справочник есть - пару выберет комбобокс
        var d = new Date()
        d.setDate(d.getDate() - 1)

        return {
            "Гос. номер": randomChars(letters, 1) + randomChars(digits, 3) + randomChars(letters, 2) + "154",
            "Марка": useDict ? "" : (hasPair ? String(brand) : "Toyota"),
            "Модель": useDict ? "" : (hasPair ? String(model) : "Camry"),
            "Тип ТС": String((controller.model.rowCount() > 0 ? modelValue(0, "Тип ТС") : null) ?? "") || "Легковой",
            "Цвет": String((controller.model.rowCount() > 0 ? modelValue(0, "Цвет") : null) ?? "") || "Белый",
            "Руль": String((controller.model.rowCount() > 0 ? modelValue(0, "Руль") : null) ?? "") || "левый",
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

        let plate = null
        if (row >= 0) {
            plate = modelValue(row, "Гос. номер")
            if (plate === null || String(plate).trim() === "")
                return
            plate = String(plate)
        }

        const fields = []
        const defaults = mode === "add" ? defaultValues() : ({})
        for (const name of carFields) {
            const value = row >= 0 ? String(modelValue(row, name) ?? "") : (defaults[name] ?? "")
            fields.push({ name: name, value: value, optional: optionalFields.indexOf(name) >= 0 })
        }

        const lines = []
        if (mode === "delete") {
            for (let c = 0; c < dataTable.columnCount; ++c)
                lines.push(dataTable.headerName(c) + ": " + String(dataTable.cellValue(row, c) ?? ""))
        }

        editorFields = mode === "delete" ? [] : fields
        editorSummary = lines.join("\n")
        editorId = plate
        editorMode = mode

        if (mode !== "delete") {
            let brand = "", model = ""
            for (const f of fields) {
                if (f.name === "Марка")
                    brand = f.value
                else if (f.name === "Модель")
                    model = f.value
            }
            pickedBrand = brand
            pickedModel = model
            if (brandRows.length === 0)
                controller.loadBrands()
            else
                ensureModels()
        }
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
                        const text = item.value.trim()
                        if (text === "" && !item.optional)
                            return null
                        values[item.fieldName] = text
                    }
                    // модель передаём id: modelIdExpr в dll берёт его в приоритете
                    const mid = page.modelIdByName(values["Модель"])
                    if (mid > 0)
                        values["id_Модели"] = mid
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
                            readonly property bool isBrand: fieldName === "Марка"
                            readonly property bool isModel: fieldName === "Модель"
                            readonly property var items: page.optionsFor(fieldName)
                            readonly property bool useCombo: items.length > 0
                            readonly property string value: useCombo ? combo.currentText : input.text
                            readonly property bool filled: value.trim() !== ""
                            property alias input: input

                            // Выбор восстанавливается и при первой загрузке, и после смены марки
                            function restore() {
                                if (!useCombo) {
                                    combo.currentIndex = -1
                                    return
                                }
                                const wanted = isBrand ? page.pickedBrand
                                             : isModel ? page.pickedModel
                                             : String(modelData.value ?? "")
                                const i = items.indexOf(wanted)
                                combo.currentIndex = i >= 0 ? i : 0
                                if (isBrand) {
                                    if (combo.currentText !== page.pickedBrand)
                                        page.pickBrand(combo.currentText)
                                } else if (isModel) {
                                    page.pickedModel = combo.currentText
                                }
                            }

                            Component.onCompleted: {
                                restore()
                                if (index === 0) {
                                    if (useCombo) {
                                        combo.forceActiveFocus()
                                    } else {
                                        input.forceActiveFocus()
                                        input.selectAll()
                                    }
                                }
                            }

                            onItemsChanged: restore()

                            Layout.fillWidth: true
                            Layout.preferredWidth: 220
                            Layout.minimumWidth: 140
                            Layout.alignment: Qt.AlignTop
                            spacing: 4

                            Text {
                                text: fieldBox.fieldName + (fieldBox.optional ? "" : " *")
                                textFormat: Text.PlainText
                                color: Theme.text
                                font.pixelSize: Theme.fs(13)
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            ComboBox {
                                id: combo
                                visible: fieldBox.useCombo
                                Layout.fillWidth: true
                                Layout.preferredHeight: 32
                                model: fieldBox.items
                                font.pixelSize: Theme.fs(14)
                                leftPadding: 10
                                rightPadding: 28

                                onActivated: {
                                    if (fieldBox.isBrand)
                                        page.pickBrand(currentText)
                                    else if (fieldBox.isModel)
                                        page.pickedModel = currentText
                                }

                                background: Rectangle {
                                    radius: Theme.radiusControl
                                    color: Theme.inputBg
                                    border.width: 1
                                    border.color: combo.activeFocus ? Theme.accent : Theme.border
                                }

                                contentItem: Text {
                                    text: combo.currentText
                                    color: Theme.text
                                    font: combo.font
                                    verticalAlignment: Text.AlignVCenter
                                    elide: Text.ElideRight
                                }

                                indicator: Text {
                                    x: combo.width - width - 10
                                    y: (combo.height - height) / 2
                                    text: "▾"
                                    color: Theme.textMuted
                                    font.pixelSize: Theme.fs(12)
                                }

                                delegate: ItemDelegate {
                                    id: optionItem
                                    required property var modelData
                                    required property int index
                                    width: combo.width
                                    height: 30
                                    highlighted: combo.highlightedIndex === index

                                    contentItem: Text {
                                        text: String(optionItem.modelData)
                                        color: Theme.text
                                        font.pixelSize: Theme.fs(14)
                                        verticalAlignment: Text.AlignVCenter
                                        elide: Text.ElideRight
                                    }
                                    background: Rectangle {
                                        color: optionItem.highlighted ? Theme.hover : "transparent"
                                    }
                                }

                                popup: Popup {
                                    y: combo.height + 2
                                    width: combo.width
                                    padding: 1
                                    implicitHeight: Math.min(optionList.contentHeight + 2, 260)

                                    contentItem: ListView {
                                        id: optionList
                                        clip: true
                                        model: combo.popup.visible ? combo.delegateModel : null
                                        currentIndex: combo.highlightedIndex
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
                                visible: !fieldBox.useCombo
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