import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Gai

// Назначение владельца автомобиля: поиск по физлицам/юрлицам.
// Данные ищет и привязывает CarsBackend: searchOwners / bindOwner / clearOwner.
EditorOverlay {
    id: root

    property var controller: null
    property string plate: ""
    property string carTitle: ""
    property string currentOwner: ""
    property bool legal: false          // false - физлица, true - юрлица
    property string query: ""

    readonly property var ownersModel: controller && controller.ownersModel !== undefined
                                       ? controller.ownersModel : null
    readonly property bool backendReady: controller
                                         && typeof controller.searchOwners === "function"
                                         && typeof controller.bindOwner === "function"

    // Вызывается из CarsPage. Третий аргумент необязателен: значения всегда
    // приводятся к строке, чтобы undefined/null не попали в QString-свойство.
    function openFor(plateValue, title, ownerValue) {
        plate = String(plateValue === undefined || plateValue === null ? "" : plateValue)
        carTitle = String(title === undefined || title === null ? "" : title)
        currentOwner = String(ownerValue === undefined || ownerValue === null ? "" : ownerValue)
        query = ""
        open = true
        search()
    }

    function search() {
        if (!controller || !open)
            return
        if (!backendReady) {
            console.warn("CarsBackend: нет searchOwners()/bindOwner() — пересобери OWNERS.dll")
            return
        }
        controller.searchOwners(legal, String(query))
    }

    function switchKind(toLegal) {
        if (legal === toLegal)
            return
        legal = toLegal
        search()
    }

    function bindRow(row) {
        if (!backendReady || row < 0 || !ownersModel)
            return
        const raw = ownersModel.value(row, "id")
        const entityId = Number(raw === undefined || raw === null ? 0 : raw)
        if (entityId > 0)
            controller.bindOwner(plate, legal, entityId)
    }

    function unbind() {
        if (backendReady && typeof controller.clearOwner === "function" && plate !== "")
            controller.clearOwner(plate)
    }

    onCancelRequested: root.open = false

    Timer {
        id: debounce
        interval: 300
        repeat: false
        onTriggered: root.search()
    }

    Connections {
        target: root.controller
        ignoreUnknownSignals: true

        function onOwnerBound() {
            root.currentOwner = ""
            root.open = false
        }
    }

    content: Component {
        ColumnLayout {
            spacing: 10

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    text: qsTr("Владелец автомобиля")
                    color: Theme.text
                    font.pixelSize: Theme.fs(16)
                }
                Text {
                    text: root.carTitle
                    textFormat: Text.PlainText
                    color: Theme.textMuted
                    font.pixelSize: Theme.fs(13)
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                Text {
                    text: root.currentOwner !== ""
                          ? qsTr("Сейчас: %1").arg(root.currentOwner)
                          : qsTr("Сейчас: владелец не назначен")
                    textFormat: Text.PlainText
                    color: root.currentOwner !== "" ? Theme.accent : Theme.textDisabled
                    font.pixelSize: Theme.fs(12)
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                PanelButton {
                    text: qsTr("Физлицо")
                    accent: root.legal ? Theme.panel : Theme.accent
                    textColor: root.legal ? Theme.text : Theme.onaccent
                    Layout.fillWidth: false
                    Layout.preferredWidth: 100
                    Layout.preferredHeight: 32
                    onClicked: root.switchKind(false)
                }
                PanelButton {
                    text: qsTr("Юрлицо")
                    accent: root.legal ? Theme.accent : Theme.panel
                    textColor: root.legal ? Theme.onaccent : Theme.text
                    Layout.fillWidth: false
                    Layout.preferredWidth: 100
                    Layout.preferredHeight: 32
                    onClicked: root.switchKind(true)
                }

                TextField {
                    id: searchField
                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    text: root.query
                    placeholderText: root.legal ? qsTr("Название или аббревиатура…")
                                                : qsTr("Фамилия, имя или отчество…")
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
                        border.color: searchField.activeFocus ? Theme.accent : Theme.border
                    }
                    onTextEdited: {
                        root.query = text
                        debounce.restart()
                    }
                    onAccepted: root.search()
                    Component.onCompleted: forceActiveFocus()
                }
            }

            DateTable {
                id: results
                Layout.fillWidth: true
                Layout.minimumWidth: 520
                Layout.preferredHeight: 240
                model: root.ownersModel
                headerHeight: 32
                rowHeight: 30
                radius: Theme.radiusControl
            }

            Text {
                visible: results.rowCount === 0
                Layout.fillWidth: true
                text: !root.backendReady
                      ? qsTr("Модуль автомобилей не поддерживает подбор владельца — пересобери OWNERS.dll")
                      : (root.controller && root.controller.ownersBusy
                         ? qsTr("Поиск…")
                         : qsTr("Никого не найдено. Измените запрос."))
                textFormat: Text.PlainText
                color: Theme.textMuted
                font.pixelSize: Theme.fs(13)
                wrapMode: Text.Wrap
            }

            Text {
                visible: text !== ""
                Layout.fillWidth: true
                text: root.controller ? String(root.controller.lastError ?? "") : ""
                textFormat: Text.PlainText
                color: Theme.danger
                font.pixelSize: Theme.fs(13)
                wrapMode: Text.Wrap
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                PanelButton {
                    text: qsTr("Снять владельца")
                    accent: Theme.panel
                    textColor: Theme.text
                    Layout.fillWidth: false
                    Layout.preferredWidth: 150
                    Layout.preferredHeight: 32
                    enabled: root.currentOwner !== "" && root.backendReady
                    onClicked: root.unbind()
                }

                Item { Layout.fillWidth: true }

                PanelButton {
                    text: qsTr("Привязать")
                    accent: Theme.accent
                    Layout.fillWidth: false
                    Layout.preferredWidth: 120
                    Layout.preferredHeight: 32
                    enabled: results.hasSelection && root.backendReady
                    onClicked: root.bindRow(results.selectedRow)
                }
                PanelButton {
                    text: qsTr("Отмена")
                    accent: Theme.panel
                    textColor: Theme.text
                    Layout.fillWidth: false
                    Layout.preferredWidth: 100
                    Layout.preferredHeight: 32
                    onClicked: root.open = false
                }
            }
        }
    }
}