import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Gai

// Единый стиль комбобокса для всех страниц (тот вид, что в форме автомобиля).
// Снаружи задаются только логика: model, textRole/valueRole, currentIndex, onActivated.
// Оформление (фон, текст, стрелка, пункты списка, всплывашка) уже внутри.
ComboBox {
    id: combo

    Layout.fillWidth: true
    Layout.preferredHeight: 32
    font.pixelSize: Theme.fs(14)
    leftPadding: 10
    rightPadding: 28

    background: Rectangle {
        radius: Theme.radiusControl
        color: Theme.inputBg
        border.width: 1
        border.color: combo.activeFocus ? Theme.accent : Theme.border
    }

    contentItem: Text {
        text: combo.currentText
        color: combo.currentText === "" ? Theme.textDisabled : Theme.text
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

    // Пункты выпадающего списка: работает и со строками, и с объектами {text, value}
    delegate: ItemDelegate {
        id: optionItem
        required property var modelData
        required property int index
        width: combo.width
        height: 30
        highlighted: combo.highlightedIndex === index

        contentItem: Text {
            text: (optionItem.modelData && typeof optionItem.modelData === "object"
                   && combo.textRole !== "")
                  ? String(optionItem.modelData[combo.textRole] ?? "")
                  : String(optionItem.modelData)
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
        implicitHeight: Math.min(comboList.contentHeight + 2, 260)

        contentItem: ListView {
            id: comboList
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