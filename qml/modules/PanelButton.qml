import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Кнопка нижней панели и панели-редактора
Button {
    id: btn
    property color accent: "#3a3d41"
    property color textColor: "#ffffff"

    Layout.fillWidth: true
    Layout.preferredHeight: 28
    hoverEnabled: true
    focusPolicy: Qt.NoFocus


    contentItem: Text {
        text: btn.text
        color: btn.enabled ? btn.textColor : "#808080"
        font.pixelSize: 14
        elide: Text.ElideRight
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }
    background: Rectangle {
        radius: 6
        color: !btn.enabled ? "#2a2a2c"
             : btn.down ? Qt.darker(btn.accent, 1.2)
             : btn.hovered ? Qt.lighter(btn.accent, 1.15)
             : btn.accent
    }
}
