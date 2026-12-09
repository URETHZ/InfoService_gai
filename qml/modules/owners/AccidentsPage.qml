import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Gai

// Раздел «ДТП» (AccidentsBackend из OWNERS.dll): просмотр происшествий и добавление нового
// вместе с участниками. Участники ДТП - автомобили, их подбирают поиском (CarSearchField).
// Значения полей проверяются здесь, до отправки в БД (правила повторяют CHECK таблицы "ДТП").
Page {
    id: page

    property var controller

    readonly property int headerHeight: 35
    readonly property int rowHeight: 32
    readonly property int tableRadius: 8

    // Форма добавления и карточка участников
    property bool editorOpen: false
    property bool participantsOpen: false
    property string participantsTitle: ""
    property int participantsCount: -1      // -1 - список ещё загружается

    // Справочники для полей формы: [{ text, value }], первым идёт пункт «не указано»
    property var cityList: []
    property var streetList: []
    property var inspectorList: []

    background: null

    Component.onCompleted: {
        if (!controller) {
            console.error("Не удалось загрузить AccidentsBackend из OWNERS.dll")
            return
        }
        controller.loadData()
        controller.loadLookups()
    }

    Connections {
        target: page.controller
        ignoreUnknownSignals: true
        function onErrorOccurred() {
            if (page.controller.lastError !== "")
                queryPanel.expand()
        }
        function onCitiesLoaded() {
            page.cityList = page.buildList(page.controller.citiesModel, "Название", qsTr("— не указан —"))
        }
        function onStreetsLoaded() {
            page.streetList = page.buildList(page.controller.streetsModel, "Название", qsTr("— не указана —"))
        }
        function onInspectorsLoaded() {
            page.inspectorList = page.buildList(page.controller.inspectorsModel, "Инспектор", qsTr("— не назначен —"))
        }
        function onParticipantsLoaded() {
            page.participantsCount = page.controller.participantsModel.rowCount()
        }
    }

    Shortcut {
        sequence: "F5"
        enabled: page.visible
        onActivated: if (page.controller) page.controller.loadData()
    }
    Shortcut {
        sequence: "Esc"
        enabled: page.editorOpen
        onActivated: page.closeEditor()
    }
    Shortcut {
        sequence: "Esc"
        enabled: page.participantsOpen
        onActivated: page.closeParticipants()
    }

    function selectedRow() { return dataTable.selectedRow }

    function modelValue(row, name) {
        const v = controller.model.value(row, name)
        return v === undefined ? null : v
    }

    // Модель справочника -> список для ComboBox
    function buildList(model, labelRole, emptyText) {
        const list = [{ text: emptyText, value: "" }]
        if (model) {
            for (let r = 0; r < model.rowCount(); ++r)
                list.push({ text: String(model.value(r, labelRole) ?? ""),
                            value: String(model.value(r, "id")) })
        }
        return list
    }

    // ---------- проверка значений (до отправки в БД) ----------
    // Возвращают текст ошибки или "" для допустимого значения

    function dateTimeError(text) {
        const t = String(text).trim()
        if (t === "")
            return qsTr("Укажите дату и время ДТП")
        const m = /^(\d{2})\.(\d{2})\.(\d{4}) (\d{2}):(\d{2})$/.exec(t)
        if (!m)
            return qsTr("Дата и время: ДД.ММ.ГГГГ ЧЧ:ММ")
        const day = Number(m[1]), month = Number(m[2]), year = Number(m[3])
        const hour = Number(m[4]), minute = Number(m[5])
        const dt = new Date(year, month - 1, day, hour, minute)
        if (dt.getFullYear() !== year || dt.getMonth() !== month - 1 || dt.getDate() !== day
                || hour > 23 || minute > 59)
            return qsTr("Такой даты или времени не существует")
        if (year < 1900)
            return qsTr("Год ДТП не может быть раньше 1900")
        if (dt.getTime() > Date.now())
            return qsTr("Дата и время ДТП не могут быть в будущем")
        return ""
    }

    function houseError(text) {
        const t = String(text).trim()
        if (t === "")
            return ""                    // поле необязательное
        if (t.length > 10)
            return qsTr("Номер дома: не более 10 символов")
        if (!/^[0-9]+[а-яА-Я]?$/.test(t))
            return qsTr("Номер дома: цифры и не более одной русской буквы (например, 25А)")
        return ""
    }

    function descriptionError(text) {
        return String(text).length > 1000 ? qsTr("Описание: не более 1000 символов") : ""
    }

    // ---------- открытие и закрытие панелей ----------

    function openEditor() {
        if (!controller)
            return
        controller.clearStatus()
        controller.loadLookups()         // справочники могли измениться с прошлого открытия
        editorOpen = true
    }

    function closeEditor() { editorOpen = false }

    function saveEditor() {
        if (!editorOpen || !controller)
            return
        const values = overlay.contentItem ? overlay.contentItem.collect() : null
        if (!values)
            return                       // есть ошибки - причина показана в форме
        if (controller.addRow(values))
            closeEditor()
    }

    function openParticipants() {
        const row = selectedRow()
        if (!controller || row < 0)
            return
        const id = Number(modelValue(row, "id") ?? 0)
        if (id <= 0)
            return
        participantsTitle = String(modelValue(row, "Дата и время") ?? "") + " · "
                            + String(modelValue(row, "Тип ДТП") ?? "")
        participantsCount = -1
        controller.clearParticipants()
        controller.loadParticipants(id)
        participantsOpen = true
    }

    function closeParticipants() {
        participantsOpen = false
        if (controller)
            controller.clearParticipants()
    }

    function runUserQuery() {
        if (controller)
            controller.executeUserQuery(queryPanel.sqlText)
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
                        text: qsTr("Добавить")
                        visible: page.controller ? page.controller.canAdd : false
                        onClicked: page.openEditor()
                    }
                    PanelButton {
                        text: qsTr("Участники")
                        visible: page.controller ? page.controller.canSelect : false
                        enabled: dataTable.hasSelection
                        onClicked: page.openParticipants()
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

    // --- ФОРМА ДОБАВЛЕНИЯ ДТП: поверх всего модуля ---
    EditorOverlay {
        id: overlay
        anchors.fill: parent
        open: page.editorOpen
        onCancelRequested: page.closeEditor()

        content: Component {
            ColumnLayout {
                id: form
                spacing: 12

                property bool peopleTab: false   // false - «Обстоятельства», true - «Участники»
                property var people: []          // [{ plate, label }]
                property string notice: ""

                readonly property string dateError: page.dateTimeError(dateField.text)
                readonly property string houseErr: page.houseError(houseField.text)
                readonly property string descErr: page.descriptionError(descField.text)
                readonly property string peopleError: people.length === 0
                                                      ? qsTr("Добавьте хотя бы одного участника ДТП") : ""
                readonly property string firstError: dateError !== "" ? dateError
                                                   : houseErr !== "" ? houseErr
                                                   : descErr !== "" ? descErr
                                                   : peopleError
                readonly property bool valid: firstError === ""

                // Начальные значения при каждом открытии формы
                function reset() {
                    dateField.text = Qt.formatDateTime(new Date(), "dd.MM.yyyy HH:mm")
                    typeCombo.currentIndex = 0
                    sevCombo.currentIndex = 1         // «средняя»
                    fledCombo.currentIndex = 1        // «Нет»
                    cityCombo.currentIndex = 0
                    streetCombo.currentIndex = 0
                    inspCombo.currentIndex = 0
                    houseField.text = ""
                    descField.text = ""
                    people = []
                    notice = ""
                    peopleTab = false
                    carSearch.selectedPlate = ""
                    carSearch.selectedLabel = ""
                    carSearch.query = ""
                    carSearch.search()
                    dateField.forceActiveFocus()
                    dateField.selectAll()
                }

                // Значения для addRow или null, если есть ошибки
                function collect() {
                    if (!valid)
                        return null
                    return {
                        "Дата и время": dateField.text.trim(),
                        "Тип ДТП": typeCombo.currentText,
                        "Степень тяжести": sevCombo.currentText,
                        "id_Города": String(cityCombo.currentValue ?? ""),
                        "id_Улицы": String(streetCombo.currentValue ?? ""),
                        "id_Инспектора": String(inspCombo.currentValue ?? ""),
                        "Дом": houseField.text.trim(),
                        "Виновник скрылся": fledCombo.currentIndex === 0 ? "Да" : "Нет",   // не переводимый текст: его ждёт dll
                        "Описание": descField.text.trim(),
                        "Участники": people.map(p => p.plate)
                    }
                }

                function addPerson() {
                    const plate = carSearch.selectedPlate
                    if (plate === "")
                        return
                    if (people.some(p => p.plate === plate)) {
                        notice = qsTr("Автомобиль %1 уже в списке участников").arg(plate)
                        return
                    }
                    const list = people.slice()
                    list.push({ plate: plate, label: carSearch.selectedLabel })
                    people = list
                    notice = ""
                    carSearch.selectedPlate = ""
                    carSearch.selectedLabel = ""
                }

                function removePerson(index) {
                    const list = people.slice()
                    list.splice(index, 1)
                    people = list
                    notice = ""
                }

                Component.onCompleted: reset()
                Connections {
                    target: page
                    function onEditorOpenChanged() {
                        if (page.editorOpen)
                            form.reset()
                    }
                }

                Text {
                    text: qsTr("Новое ДТП")
                    color: Theme.text
                    font.pixelSize: Theme.fs(16)
                    Layout.fillWidth: true
                }

                // Вкладки
                RowLayout {
                    spacing: 6
                    PanelButton {
                        text: qsTr("Обстоятельства")
                        accent: form.peopleTab ? Theme.panel : Theme.accent
                        textColor: form.peopleTab ? Theme.text : "#ffffff"
                        Layout.fillWidth: false
                        Layout.preferredWidth: 140
                        Layout.preferredHeight: 28
                        onClicked: form.peopleTab = false
                    }
                    PanelButton {
                        text: qsTr("Участники (%1)").arg(form.people.length)
                        accent: form.peopleTab ? Theme.accent : Theme.panel
                        textColor: form.peopleTab ? "#ffffff" : Theme.text
                        Layout.fillWidth: false
                        Layout.preferredWidth: 140
                        Layout.preferredHeight: 28
                        onClicked: form.peopleTab = true
                    }
                }

                // --- вкладка «Обстоятельства» ---
                GridLayout {
                    visible: !form.peopleTab
                    Layout.fillWidth: true
                    Layout.preferredWidth: 560
                    columns: 2
                    columnSpacing: 12
                    rowSpacing: 8

                    // Дата и время
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 270
                        Layout.alignment: Qt.AlignTop
                        spacing: 4
                        Text {
                            text: qsTr("Дата и время") + " *"
                            color: Theme.text
                            font.pixelSize: Theme.fs(13)
                        }
                        TextField {
                            id: dateField
                            Layout.fillWidth: true
                            Layout.preferredHeight: 32
                            placeholderText: qsTr("ДД.ММ.ГГГГ ЧЧ:ММ")
                            maximumLength: 16
                            validator: RegularExpressionValidator { regularExpression: /[0-9.: ]{0,16}/ }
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
                                border.color: form.dateError !== "" ? Theme.danger
                                              : dateField.activeFocus ? Theme.accent : Theme.border
                            }
                            onAccepted: page.saveEditor()
                        }
                        Text {
                            visible: form.dateError !== ""
                            text: form.dateError
                            color: Theme.danger
                            font.pixelSize: Theme.fs(12)
                            wrapMode: Text.Wrap
                            Layout.fillWidth: true
                        }
                    }

                    // Тип ДТП
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 270
                        Layout.alignment: Qt.AlignTop
                        spacing: 4
                        Text {
                            text: qsTr("Тип ДТП") + " *"
                            color: Theme.text
                            font.pixelSize: Theme.fs(13)
                        }
                        StyledComboBox {
                            id: typeCombo
                            model: page.controller ? page.controller.accidentTypes : []
                        }
                    }

                    // Степень тяжести
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 270
                        Layout.alignment: Qt.AlignTop
                        spacing: 4
                        Text {
                            text: qsTr("Степень тяжести") + " *"
                            color: Theme.text
                            font.pixelSize: Theme.fs(13)
                        }
                        StyledComboBox {
                            id: sevCombo
                            model: page.controller ? page.controller.severities : []
                        }
                    }

                    // Виновник скрылся
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 270
                        Layout.alignment: Qt.AlignTop
                        spacing: 4
                        Text {
                            text: qsTr("Виновник скрылся") + " *"
                            color: Theme.text
                            font.pixelSize: Theme.fs(13)
                        }
                        StyledComboBox {
                            id: fledCombo
                            model: [qsTr("Да"), qsTr("Нет")]
                        }
                    }

                    // Город
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 270
                        Layout.alignment: Qt.AlignTop
                        spacing: 4
                        Text {
                            text: qsTr("Город")
                            color: Theme.text
                            font.pixelSize: Theme.fs(13)
                        }
                        StyledComboBox {
                            id: cityCombo
                            model: page.cityList
                            textRole: "text"
                            valueRole: "value"
                        }
                    }

                    // Улица
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 270
                        Layout.alignment: Qt.AlignTop
                        spacing: 4
                        Text {
                            text: qsTr("Улица")
                            color: Theme.text
                            font.pixelSize: Theme.fs(13)
                        }
                        StyledComboBox {
                            id: streetCombo
                            model: page.streetList
                            textRole: "text"
                            valueRole: "value"
                        }
                    }

                    // Номер ближайшего дома
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 270
                        Layout.alignment: Qt.AlignTop
                        spacing: 4
                        Text {
                            text: qsTr("Номер ближайшего дома")
                            color: Theme.text
                            font.pixelSize: Theme.fs(13)
                        }
                        TextField {
                            id: houseField
                            Layout.fillWidth: true
                            Layout.preferredHeight: 32
                            placeholderText: qsTr("например, 25А")
                            maximumLength: 10
                            validator: RegularExpressionValidator { regularExpression: /[0-9]{0,9}[а-яА-Я]?/ }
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
                                border.color: form.houseErr !== "" ? Theme.danger
                                              : houseField.activeFocus ? Theme.accent : Theme.border
                            }
                            onAccepted: page.saveEditor()
                        }
                        Text {
                            visible: form.houseErr !== ""
                            text: form.houseErr
                            color: Theme.danger
                            font.pixelSize: Theme.fs(12)
                            wrapMode: Text.Wrap
                            Layout.fillWidth: true
                        }
                    }

                    // Инспектор
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 270
                        Layout.alignment: Qt.AlignTop
                        spacing: 4
                        Text {
                            text: qsTr("Инспектор")
                            color: Theme.text
                            font.pixelSize: Theme.fs(13)
                        }
                        StyledComboBox {
                            id: inspCombo
                            model: page.inspectorList
                            textRole: "text"
                            valueRole: "value"
                        }
                    }

                    // Описание
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.columnSpan: 2
                        Layout.alignment: Qt.AlignTop
                        spacing: 4
                        Text {
                            text: qsTr("Описание")
                            color: Theme.text
                            font.pixelSize: Theme.fs(13)
                        }
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 64
                            radius: Theme.radiusControl
                            color: Theme.inputBg
                            border.width: 1
                            border.color: form.descErr !== "" ? Theme.danger
                                          : descField.activeFocus ? Theme.accent : Theme.border
                            clip: true

                            ScrollView {
                                anchors.fill: parent
                                TextArea {
                                    id: descField
                                    wrapMode: TextEdit.Wrap
                                    color: Theme.text
                                    selectionColor: Theme.accent
                                    selectByMouse: true
                                    font.pixelSize: Theme.fs(14)
                                    leftPadding: 10
                                    rightPadding: 10
                                    topPadding: 6
                                    placeholderText: qsTr("Что произошло (необязательно)")
                                    // Описание: не более 1000 символов (то же ограничивает модуль)
                                    onTextChanged: if (length > 1000) remove(1000, length)
                                    placeholderTextColor: Theme.textDisabled
                                    background: null
                                }
                            }
                        }
                        Text {
                            visible: form.descErr !== ""
                            text: form.descErr
                            color: Theme.danger
                            font.pixelSize: Theme.fs(12)
                            wrapMode: Text.Wrap
                            Layout.fillWidth: true
                        }
                    }
                }

                // --- вкладка «Участники» ---
                ColumnLayout {
                    visible: form.peopleTab
                    Layout.fillWidth: true
                    Layout.preferredWidth: 560
                    spacing: 8

                    Text {
                        text: qsTr("Найдите автомобиль и добавьте его в список участников")
                        color: Theme.textMuted
                        font.pixelSize: Theme.fs(13)
                        wrapMode: Text.Wrap
                        Layout.fillWidth: true
                    }

                    CarSearchField {
                        id: carSearch
                        Layout.fillWidth: true
                        controller: page.controller
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        PanelButton {
                            text: qsTr("Добавить в участники")
                            accent: Theme.accent
                            Layout.fillWidth: false
                            Layout.preferredWidth: 180
                            Layout.preferredHeight: 30
                            enabled: carSearch.filled
                            onClicked: form.addPerson()
                        }
                        Text {
                            text: form.notice
                            visible: form.notice !== ""
                            color: Theme.warning
                            font.pixelSize: Theme.fs(13)
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }

                    Flow {
                        Layout.fillWidth: true
                        spacing: 6
                        Repeater {
                            model: form.people
                            delegate: Rectangle {
                                id: chip
                                required property var modelData
                                required property int index
                                width: chipText.implicitWidth + 36
                                height: 26
                                radius: 13
                                color: Theme.accent
                                Text {
                                    id: chipText
                                    anchors.left: parent.left
                                    anchors.leftMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: chip.modelData.label
                                    textFormat: Text.PlainText
                                    color: "#ffffff"
                                    font.pixelSize: Theme.fs(13)
                                }
                                Text {
                                    anchors.right: parent.right
                                    anchors.rightMargin: 9
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "×"
                                    color: "#ffffff"
                                    font.pixelSize: Theme.fs(15)
                                    MouseArea {
                                        anchors.fill: parent
                                        anchors.margins: -4
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: form.removePerson(chip.index)
                                    }
                                }
                            }
                        }
                    }
                }

                // Причина, по которой нельзя сохранить, либо ответ БД на прошлую попытку
                Text {
                    readonly property string message: !form.valid ? form.firstError
                                                      : (page.controller ? page.controller.lastError : "")
                    visible: message !== ""
                    text: message
                    textFormat: Text.PlainText
                    color: Theme.danger
                    font.pixelSize: Theme.fs(13)
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                    Layout.preferredWidth: 560
                    Layout.maximumWidth: 560
                }

                RowLayout {
                    Layout.alignment: Qt.AlignRight
                    spacing: 8

                    PanelButton {
                        text: qsTr("Сохранить")
                        accent: Theme.accent
                        Layout.fillWidth: false
                        Layout.preferredWidth: 100
                        Layout.preferredHeight: 32
                        enabled: form.valid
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

    // --- КАРТОЧКА «УЧАСТНИКИ ДТП»: поверх всего модуля ---
    EditorOverlay {
        id: participantsOverlay
        anchors.fill: parent
        open: page.participantsOpen
        onCancelRequested: page.closeParticipants()

        content: Component {
            ColumnLayout {
                spacing: 10

                Text {
                    text: qsTr("Участники ДТП")
                    color: Theme.text
                    font.pixelSize: Theme.fs(16)
                    Layout.fillWidth: true
                }
                Text {
                    text: page.participantsTitle
                    textFormat: Text.PlainText
                    color: Theme.textMuted
                    font.pixelSize: Theme.fs(13)
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                    Layout.maximumWidth: 620
                }

                DateTable {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 620
                    Layout.minimumWidth: 320
                    Layout.preferredHeight: 220
                    model: page.controller ? page.controller.participantsModel : null
                    headerHeight: 30
                    rowHeight: 28
                    radius: Theme.radiusControl
                }

                Text {
                    visible: page.participantsCount === 0
                    text: qsTr("Участники не указаны.")
                    color: Theme.warning
                    font.pixelSize: Theme.fs(13)
                }

                PanelButton {
                    text: qsTr("Закрыть")
                    accent: Theme.panel
                    textColor: Theme.text
                    Layout.alignment: Qt.AlignRight
                    Layout.fillWidth: false
                    Layout.preferredWidth: 100
                    Layout.preferredHeight: 32
                    onClicked: page.closeParticipants()
                }
            }
        }
    }
}
