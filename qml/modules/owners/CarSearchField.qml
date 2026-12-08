import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Gai

// Выбор автомобиля поиском (госномер / марка / модель) — как подбор владельца по ФИО.
// Данные ищет бэкенд через searchCars(text), результат кладёт в carsSearchModel.
// Наружу отдаёт value() - выбранный госномер (ключ для ТехОсмотр/Угон).
ColumnLayout {
    id: root
    spacing: 6

    property var controller: null
    property string selectedPlate: ""   // выбранный госномер (значение для записи)
    property string selectedLabel: ""   // подпись выбранного автомобиля
    property string query: ""

    readonly property bool filled: selectedPlate !== ""

    function value() {
        return selectedPlate
    }

    function search() {
        if (!controller || typeof controller.searchCars !== "function")
            return
        controller.searchCars(query)
    }

    function pickSelected() {
        if (!results.hasSelection || !controller)
            return
        const m = controller.carsSearchModel
        if (!m)
            return
        const row = results.selectedRow
        const plate = String(m.value(row, "Гос. номер") ?? "")
        if (plate === "")
            return
        const car = String(m.value(row, "Автомобиль") ?? "")
        selectedPlate = plate
        selectedLabel = plate + (car !== "" ? " · " + car : "")
    }

    Component.onCompleted: search()   // при открытии формы сразу показываем первые записи

    Timer {
        id: debounce
        interval: 300
        repeat: false
        onTriggered: root.search()
    }

    TextField {
        id: searchField
        Layout.fillWidth: true
        Layout.preferredHeight: 32
        text: root.query
        placeholderText: qsTr("Госномер, марка или модель…")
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
            root.selectedPlate = ""   // запрос изменился - прежний выбор недействителен
            root.selectedLabel = ""
            debounce.restart()
        }
        Component.onCompleted: forceActiveFocus()
    }

    DateTable {
        id: results
        Layout.fillWidth: true
        Layout.minimumWidth: 320
        Layout.preferredHeight: 160
        model: root.controller ? root.controller.carsSearchModel : null
        headerHeight: 30
        rowHeight: 28
        radius: Theme.radiusControl
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        PanelButton {
            text: qsTr("Выбрать")
            accent: Theme.accent
            Layout.fillWidth: false
            Layout.preferredWidth: 110
            Layout.preferredHeight: 30
            enabled: results.hasSelection
            onClicked: root.pickSelected()
        }

        Text {
            text: root.selectedLabel !== "" ? qsTr("Выбрано: %1").arg(root.selectedLabel) : ""
            textFormat: Text.PlainText
            color: Theme.success
            font.pixelSize: Theme.fs(13)
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
    }
}