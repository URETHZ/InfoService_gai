import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs
import Gai

// Страница отчёта (модуль DOCS и любые другие, чей контроллер - IReportBackend):
// таблица с данными отчёта, внизу кнопки выгрузки в Word/Excel и поле своего SELECT-запроса.
// Устроена так же, как DictionaryPage: таблица DateTable, нижний блок QueryPanel,
// панель поверх модуля EditorOverlay
Page {
    id: page
    property var controller

    readonly property int headerHeight: 35
    readonly property int rowHeight: 32
    readonly property int tableRadius: 8

    // Панель выгрузки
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

    Shortcut {
        sequence: "Esc"
        enabled: page.exportOpen
        onActivated: page.closeExport()
    }

    Component.onCompleted: {
        if (!controller)
            return
        exportDir = controller.defaultExportDir
        controller.loadData()
    }

    function openExport(format) {
        if (!controller)
            return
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

    function runUserQuery() {
        if (controller)
            controller.executeUserQuery(queryPanel.sqlText)
    }

    FolderDialog {
        id: folderDialog
        title: "Папка для сохранения"
        currentFolder: page.controller ? page.controller.toUrl(page.exportDir) : ""
        onAccepted: page.exportDir = page.controller.toLocalPath(selectedFolder)
    }

    // Ошибка при свёрнутом блоке: раскрываем его, иначе её не будет видно
    Connections {
        target: page.controller
        function onStatusChanged() {
            if (page.controller.lastError !== "" || page.controller.lastInfo !== "")
                queryPanel.expand()
        }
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
            infoMessage: page.controller ? page.controller.lastInfo : ""
            buttonsWidth: Math.max(200, page.width * 0.2)
            placeholder: "Свой SELECT для выгрузки, например: SELECT * FROM maindatabase.\"Автомобиль\"   (Ctrl+Enter - выполнить)"
            onRunRequested: page.runUserQuery()

            buttons: Component {
                ColumnLayout {
                    spacing: 4

                    PanelButton {
                        text: "Экспорт в Word"
                        accent: "#2b579a"
                        iconSource: Qt.resolvedUrl("../../images/icons/word.svg")
                        visible: page.controller ? page.controller.canSelect : false
                        enabled: dataTable.rowCount > 0
                        onClicked: page.openExport("word")
                    }
                    PanelButton {
                        text: "Экспорт в Excel"
                        accent: "#217346"
                        iconSource: Qt.resolvedUrl("../../images/icons/excel.svg")
                        visible: page.controller ? page.controller.canSelect : false
                        enabled: dataTable.rowCount > 0
                        onClicked: page.openExport("excel")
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
                            text: "Имя файла"
                            color: "#8b8b8b"
                            font.pixelSize: 13
                        }
                        RowLayout {
                            spacing: 6
                            TextField {
                                id: nameInput
                                Layout.fillWidth: true
                                Layout.preferredHeight: 32
                                text: page.exportName
                                onTextEdited: page.exportName = text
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
                                    border.color: nameInput.activeFocus ? "#0e639c" : "#45464a"
                                }
                                onAccepted: page.runExport()
                                Component.onCompleted: {
                                    forceActiveFocus()
                                    selectAll()
                                }
                            }
                            Text {
                                text: page.exportExt
                                color: "#8b8b8b"
                                font.pixelSize: 14
                            }
                        }
                    }

                    // Папка: по умолчанию «Документы», меняется кнопкой
                    ColumnLayout {
                        Layout.preferredWidth: 340
                        spacing: 4

                        Text {
                            text: "Папка"
                            color: "#8b8b8b"
                            font.pixelSize: 13
                        }
                        RowLayout {
                            spacing: 6
                            TextField {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 32
                                readOnly: true
                                text: page.controller ? page.controller.nativePath(page.exportDir) : ""
                                color: "#d4d4d4"
                                selectByMouse: true
                                font.pixelSize: 14
                                leftPadding: 10
                                rightPadding: 10
                                verticalAlignment: TextInput.AlignVCenter
                                background: Rectangle {
                                    radius: 6
                                    color: "#1e1e1e"
                                    border.width: 1
                                    border.color: "#45464a"
                                }
                            }
                            PanelButton {
                                text: "Обзор…"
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
                            text: "Экспорт"
                            accent: "#0e639c"
                            Layout.fillWidth: false
                            Layout.preferredWidth: 100
                            Layout.preferredHeight: 32
                            enabled: page.exportName.trim() !== "" && page.exportDir !== ""
                            onClicked: page.runExport()
                        }
                        PanelButton {
                            text: "Отмена"
                            accent: "#c8c8c8"
                            textColor: "#1e1e1e"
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
                    color: "#f48771"
                    font.pixelSize: 13
                    wrapMode: Text.Wrap
                }
            }
        }
    }
}
