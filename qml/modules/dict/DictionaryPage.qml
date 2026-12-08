import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs
import QtQml.Models
import Gai

Page {
    id: page
    property var controller

    readonly property int headerHeight: 35
    readonly property int rowHeight: 32
    readonly property int tableRadius: 8

    // Редактор записи (добавление и изменение)
    property string editorMode: ""   // "" - закрыт, "add", "edit" или "delete"
    property var editorFields: []    // [{ name, value }]
    property var editorId: null      // id изменяемой или удаляемой записи
    property string editorSummary: "" // значения удаляемой записи для подтверждения
    readonly property bool editorOpen: editorMode !== ""

    // Панель выгрузки (как в отчётах)
    property string exportFormat: ""   // "" - закрыта, "word" или "excel"
    property string exportName: ""
    property string exportDir: ""      // по умолчанию «Документы» пользователя
    readonly property bool exportOpen: exportFormat !== ""
    readonly property string exportExt: exportFormat === "word" ? ".docx" : ".xlsx"

    background: null // прозрачно: виден узор рабочей области

    Shortcut {
        sequence: "F5"
        enabled: page.visible // иначе скрытые старые страницы тоже ловят F5
        onActivated: if (page.controller) page.controller.loadData()
    }

    Component.onCompleted: {
        if (!controller)
            return
        exportDir = controller.defaultExportDir
        controller.loadData()
    }

    // Выделенная в таблице строка или -1
    function selectedRow() {
        return dataTable.selectedRow
    }

    // Открывает панель. Режимы: "add", "edit" и "delete" (подтверждение).
    // Поля берутся из столбцов таблицы, кроме id. Для изменения они заполняются
    // данными выделенной строки
    // Значение по умолчанию для поля новой записи
    function defaultValue(name) {
        const inspector = { "Фамилия": "Сидоров", "Имя": "Алексей",
                            "Отчество": "Сергеевич", "Звание": "лейтенант" }
        if (inspector[name] !== undefined)
            return inspector[name]
        if (name !== "Название")
            return ""
        // Название справочника с номером, чтобы записи не повторялись
        if (controller.title === "Категория ВУ")
            return "BE"
        return controller.title + " " + Math.floor(1000 + Math.random() * 9000)
    }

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
            const value = row >= 0 ? dataTable.cellValue(row, c) : defaultValue(name)
            lines.push(name + ": " + String(value ?? ""))
            if (name === "id")
                idValue = value
            else
                fields.push({ name: name, value: String(value ?? "") })
        }
        if (mode !== "add" && idValue === null)
            return                       // без id запись не определить
        if (fields.length === 0)
            fields.push({ name: "Название", value: mode === "add" ? defaultValue("Название") : "" }) // пустой справочник: столбцов в модели нет

        editorFields = mode === "delete" ? [] : fields
        editorSummary = lines.join("\n")
        editorId = idValue === null ? null : Number(idValue)
        editorMode = mode
    }

    function closeEditor() {
        editorMode = ""
    }

    function openExport(format) {
        if (!controller)
            return
        closeEditor()
        controller.clearStatus() // старое сообщение не должно висеть в панели
        exportName = controller.defaultFileName
        exportFormat = format
    }

    function closeExport() {
        exportFormat = ""
    }

    // При успехе панель закрывается, а путь к файлу виден в поле ответа
    function runExport() {
        if (!exportOpen || !controller)
            return
        const ok = exportFormat === "word"
                 ? controller.exportToWord(exportDir, exportName)
                 : controller.exportToExcel(exportDir, exportName)
        if (ok)
            closeExport()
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
        if (editorMode === "add")
            controller.addRow(values)
        else
            controller.editRow(editorId, values)
        closeEditor()
    }

    // Отправляет текст из поля запроса. Таблицу обновляет сама dll
    function runUserQuery() {
        if (controller)
            controller.executeUserQuery(queryPanel.sqlText)
    }

    FolderDialog {
        id: folderDialog
        title: qsTr("Папка для сохранения")
        currentFolder: page.controller ? page.controller.toUrl(page.exportDir) : ""
        onAccepted: page.exportDir = page.controller.toLocalPath(selectedFolder)
    }

    // Ошибка или сообщение при свёрнутом блоке: раскрываем его, иначе их не будет видно
    Connections {
        target: page.controller
        function onErrorOccurred() {
            if (page.controller.lastError !== "")
                queryPanel.expand()
        }
        function onInfoChanged() {
            if (page.controller.lastInfo !== "")
                queryPanel.expand()
        }
    }

    Shortcut {
        sequence: "Esc"
        enabled: page.exportOpen
        onActivated: page.closeExport()
    }

    Shortcut {
        sequence: "Esc"
        enabled: page.editorOpen
        onActivated: page.closeEditor()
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
            errorMessage: page.controller ? page.controller.lastError : ""
            infoMessage: page.controller ? page.controller.lastInfo : ""
            buttonsWidth: Math.max(200, page.width * 0.2)
            minPanelHeight: 176  // добавлена строка кнопок экспорта
            panelHeight: 180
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
                    // Экспорт: две кнопки в одной строке, чтобы все кнопки помещались в блок
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        visible: page.controller ? page.controller.canSelect : false

                        PanelButton {
                            text: "Word"
                            accent: "#2b579a" // фирменный цвет Word — оставляем
                            iconSource: Qt.resolvedUrl("../../images/icons/word.svg")
                            enabled: dataTable.rowCount > 0
                            ToolTip.visible: hovered
                            ToolTip.delay: 500
                            ToolTip.text: qsTr("Экспорт в Word")
                            onClicked: page.openExport("word")
                        }
                        PanelButton {
                            text: "Excel"
                            accent: "#217346" // фирменный цвет Excel — оставляем
                            iconSource: Qt.resolvedUrl("../../images/icons/excel.svg")
                            enabled: dataTable.rowCount > 0
                            ToolTip.visible: hovered
                            ToolTip.delay: 500
                            ToolTip.text: qsTr("Экспорт в Excel")
                            onClicked: page.openExport("excel")
                        }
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
            RowLayout {
                id: form
                spacing: 12

                // значения полей или null, если какое-то пусто
                function collect() {
                    const values = {}
                    for (let i = 0; i < editorRepeater.count; ++i) {
                        const item = editorRepeater.itemAt(i)
                        if (!item)
                            continue
                        const text = item.input.text.trim()
                        if (text === "")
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
                    Layout.preferredWidth: 260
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

                RowLayout {
                    Layout.alignment: Qt.AlignBottom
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
                                if (!editorRepeater.itemAt(i)?.filled)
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

    // --- ПАНЕЛЬ ВЫГРУЗКИ: поверх всего модуля ---
    EditorOverlay {
        anchors.fill: parent
        open: page.exportOpen
        onCancelRequested: page.closeExport()

        content: Component {
            ColumnLayout {
                spacing: 10

                RowLayout {
                    spacing: 12

                    // Имя файла: расширение подставляется само
                    ColumnLayout {
                        Layout.preferredWidth: 280
                        spacing: 4

                        Text {
                            text: qsTr("Имя файла")
                            color: Theme.text
                            font.pixelSize: Theme.fs(13)
                        }
                        RowLayout {
                            spacing: 6
                            TextField {
                                id: nameInput
                                Layout.fillWidth: true
                                Layout.preferredHeight: 32
                                text: page.exportName
                                onTextEdited: page.exportName = text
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
                                    border.color: nameInput.activeFocus ? Theme.accent : Theme.border
                                }
                                onAccepted: page.runExport()
                                Component.onCompleted: {
                                    forceActiveFocus()
                                    selectAll()
                                }
                            }
                            Text {
                                text: page.exportExt
                                color: Theme.textMuted
                                font.pixelSize: Theme.fs(14)
                            }
                        }
                    }

                    // Папка: по умолчанию «Документы», меняется кнопкой
                    ColumnLayout {
                        Layout.preferredWidth: 340
                        spacing: 4

                        Text {
                            text: qsTr("Папка")
                            color: Theme.text
                            font.pixelSize: Theme.fs(13)
                        }
                        RowLayout {
                            spacing: 6
                            TextField {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 32
                                readOnly: true
                                text: page.controller ? page.controller.nativePath(page.exportDir) : ""
                                color: Theme.text
                                selectByMouse: true
                                font.pixelSize: Theme.fs(14)
                                leftPadding: 10
                                rightPadding: 10
                                verticalAlignment: TextInput.AlignVCenter
                                background: Rectangle {
                                    radius: Theme.radiusControl
                                    color: Theme.inputBg
                                    border.width: 1
                                    border.color: Theme.border
                                }
                            }
                            PanelButton {
                                text: qsTr("Обзор…")
                                Layout.fillWidth: false
                                Layout.preferredWidth: 90
                                Layout.preferredHeight: 32
                                onClicked: folderDialog.open()
                            }
                        }
                    }

                    RowLayout {
                        Layout.alignment: Qt.AlignBottom
                        spacing: 8

                        PanelButton {
                            text: qsTr("Экспорт")
                            accent: Theme.accent
                            textColor: Theme.onaccent
                            Layout.fillWidth: false
                            Layout.preferredWidth: 100
                            Layout.preferredHeight: 32
                            enabled: page.exportName.trim() !== "" && page.exportDir !== ""
                            onClicked: page.runExport()
                        }
                        PanelButton {
                            text: qsTr("Отмена")
                            accent: Theme.panel
                            textColor: Theme.text
                            Layout.fillWidth: false
                            Layout.preferredWidth: 100
                            Layout.preferredHeight: 32
                            onClicked: page.closeExport()
                        }
                    }
                }

                // Причина отказа (нет прав, плохое имя, папка недоступна и т.п.)
                Text {
                    visible: text !== ""
                    Layout.fillWidth: true
                    text: page.controller ? page.controller.lastError : ""
                    textFormat: Text.PlainText
                    color: Theme.danger
                    font.pixelSize: Theme.fs(13)
                    wrapMode: Text.Wrap
                }
            }
        }
    }
}
