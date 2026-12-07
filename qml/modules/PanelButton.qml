import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Gai

// Кнопка нижней панели и панели-редактора
Button {
    id: btn
    property color accent: Theme.control
    property color textColor: "#ffffff"
    property url iconSource: ""          // иконка справа от текста (необязательна)
    property int iconSize: 18

    readonly property bool hasIcon: iconSource.toString() !== ""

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
                font.pixelSize: 14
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
        color: !btn.enabled ? "#2a2a2c"
             : btn.down ? Qt.darker(btn.accent, 1.2)
             : btn.hovered ? Qt.lighter(btn.accent, 1.15)
             : btn.accent
        border.width: 1
        border.color: btn.enabled ? Qt.lighter(btn.accent, 1.25) : "transparent"
    }
}