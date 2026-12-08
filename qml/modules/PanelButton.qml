import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Gai

// Кнопка нижней панели и панели-редактора
Button {
    id: btn
    property color accent: Theme.panel
    property color textColor: Theme.text
    property url iconSource: ""          // иконка справа от текста (необязательна)
    property int iconSize: 18

    readonly property bool hasIcon: iconSource.toString() !== ""

    // Адаптивные цвета hover/down: в тёмной теме кнопка «светлеет»,
    // в светлой — слегка «темнеет» (чтобы выделиться на светлом фоне).
    readonly property color hoveredColor: Theme.isDark
        ? Qt.lighter(accent, 1.15)
        : Qt.darker(accent, 1.1)
    readonly property color pressedColor: Theme.isDark
        ? Qt.darker(accent, 1.2)
        : Qt.darker(accent, 1.15)
    readonly property color borderColor: Theme.isDark
        ? Qt.lighter(accent, 1.25)
        : Qt.darker(accent, 1.08)

    Layout.fillWidth: true
    Layout.preferredHeight: 28
    hoverEnabled: true
    focusPolicy: Qt.NoFocus

    contentItem: Item {
        implicitWidth: row.implicitWidth
        implicitHeight: row.implicitHeight

        Row {
            id: row
            anchors.centerIn: parent
            spacing: 8

            Text {
                text: btn.text
                color: btn.enabled ? btn.textColor : Theme.textDisabled
                font.pixelSize: Theme.fs(14)
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 10
                elide: Text.ElideRight
                verticalAlignment: Text.AlignVCenter
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, Math.max(0,
                       btn.availableWidth - (btn.hasIcon ? btn.iconSize + row.spacing : 0)))
            }
            Image {
                visible: btn.hasIcon
                source: btn.iconSource
                sourceSize: Qt.size(btn.iconSize, btn.iconSize)
                width: btn.iconSize
                height: btn.iconSize
                anchors.verticalCenter: parent.verticalCenter
                opacity: btn.enabled ? 1 : 0.4
            }
        }
    }

    background: Rectangle {
        radius: 6
        color: !btn.enabled ? Theme.control
             : btn.down ? btn.pressedColor
             : btn.hovered ? btn.hoveredColor
             : btn.accent
        border.width: 1
        border.color: btn.enabled ? btn.borderColor : "transparent"
    }
}