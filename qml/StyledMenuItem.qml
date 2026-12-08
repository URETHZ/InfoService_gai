import QtQuick
import QtQuick.Controls
import Gai

MenuItem {
    id: control
    implicitHeight: 34

    contentItem: Text {
        text: control.text
        color: control.enabled
               ? (control.highlighted ? Theme.onaccent : Theme.text)
               : Theme.textDisabled
        font.pixelSize: Theme.fs(15)
        verticalAlignment: Text.AlignVCenter
        leftPadding: 6
    }

    // стрелка у пунктов с подменю
    arrow: Text {
        x: control.width - width - 10
        anchors.verticalCenter: parent.verticalCenter
        visible: control.subMenu !== null
        text: "›"
        color: control.highlighted ? Theme.onaccent : Theme.textMuted
        font.pixelSize: Theme.fs(18)
    }

    background: Rectangle {
        color: control.highlighted ? Theme.accentHover : "transparent"
        radius: 4
    }
}