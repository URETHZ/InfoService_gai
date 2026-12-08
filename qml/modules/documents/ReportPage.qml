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
        title: qsTr("Папка для сохранения")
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
        anchors.margins: Theme.pageMargin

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
            placeholder: qsTr("Свой SELECT для выгрузки, например: SELECT * FROM maindatabase.\"Автомобиль\"   (Ctrl+Enter - выполнить)")
            onRunRequested: page.runUserQuery()

            buttons: Component {
                ColumnLayout {
                    spacing: 4

                    PanelButton {
                        text: qsTr("Экспорт в Word")
                        accent: "#2b579a" // фирменный цвет Word — оставляем
                        iconSource: Qt.resolvedUrl("../../images/icons/word.svg")
                        visible: page.controller ? page.controller.canSelect : false
                        enabled: dataTable.rowCount > 0
                        onClicked: page.openExport("word")
                    }
                    PanelButton {
                        text: qsTr("Экспорт в Excel")
                        accent: "#217346" // фирменный цвет Excel — оставляем
                        iconSource: Qt.resolvedUrl("../../images/icons/excel.svg")
                        visible: page.controller ? page.controller.canSelect : false
                        enabled: dataTable.rowCount > 0
                        onClicked: page.openExport("excel")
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
                            textColor: Theme.onaccent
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