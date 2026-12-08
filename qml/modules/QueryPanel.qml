import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Gai

// Нижний блок модуля: граница (тянется мышью, справа кнопка свернуть/развернуть),
// слева блок кнопок, справа поле SQL-запроса и поле ответа.
// Крепится к низу родителя (anchors.left/right/bottom задаёт страница), а таблица
// страницы привязывается к его верхней границе (anchors.bottom: panel.top)
//
//   QueryPanel {
//       errorMessage: controller.lastError
//       buttons: Component { ColumnLayout { PanelButton { ... } } }
//       onRunRequested: controller.executeUserQuery(sqlText)
//   }
Item {
    id: root

    property string errorMessage: ""     // красным; пусто - показывается infoMessage или «OK»
    property string infoMessage: ""      // зелёным
    property string placeholder: qsTr("SQL-запрос, например: SELECT * FROM maindatabase.\"Город\"   (Ctrl+Enter - выполнить)")
    property Component buttons           // содержимое блока кнопок (корень - ColumnLayout)
    property int buttonsWidth: 150

    readonly property int splitBarHeight: 18   // полоска с границей и кнопкой
    property real minPanelHeight: 144          // меньше нельзя: перестанут помещаться кнопки
    property real minTableHeight: 120          // таблице над блоком всегда остаётся место
    property real panelHeight: 170             // желаемая высота, меняется перетаскиванием
    property bool collapsed: false

    property alias sqlText: sqlInput.text
    signal runRequested()

    // Предел высоты блока
    readonly property real maxBodyHeight: Math.max(minPanelHeight,
        (parent ? parent.height : 0) - splitBarHeight - minTableHeight - 4)
    // Фактическая высота блока: 0 в свёрнутом виде
    property real bodyHeight: collapsed
        ? 0
        : Math.min(maxBodyHeight, Math.max(minPanelHeight, panelHeight))

    // Анимация только при сворачивании, чтобы не отставать от перетаскивания и ресайза
    property bool animateBody: false
    Behavior on bodyHeight {
        enabled: root.animateBody
        NumberAnimation {
            duration: 150
            easing.type: Easing.OutCubic
            onRunningChanged: if (!running) root.animateBody = false
        }
    }

    height: splitBarHeight + bodyHeight

    function toggle() {
        animateBody = true
        collapsed = !collapsed
    }
    // Ошибка при свёрнутом блоке: раскрываем его, иначе её не будет видно
    function expand() {
        if (collapsed)
            toggle()
    }

    // --- ГРАНИЦА ---
    Item {
        id: splitBar
        height: root.splitBarHeight
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top

        Rectangle { // линия границы
            anchors.left: parent.left
            anchors.right: toggleButton.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            height: 1
            color: splitMouse.containsMouse || splitMouse.pressed ? "#0e639c" : Theme.border
        }

        Rectangle { // ручка по центру
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: -19
            width: 40
            height: 4
            radius: 2
            visible: !root.collapsed
            color: splitMouse.containsMouse || splitMouse.pressed ? "#0e639c" : "#6a6a6a"
        }

        MouseArea {
            id: splitMouse
            anchors.fill: parent
            anchors.rightMargin: toggleButton.width + 8
            hoverEnabled: true
            preventStealing: true
            cursorShape: root.collapsed ? Qt.ArrowCursor : Qt.SizeVerCursor

            property real grabOffset: 0

            onPressed: (mouse) => {
                grabOffset = mapToItem(root.parent, mouse.x, mouse.y).y - root.y
            }
            onPositionChanged: (mouse) => {
                if (!pressed || root.collapsed)
                    return
                const y = mapToItem(root.parent, mouse.x, mouse.y).y - grabOffset
                root.panelHeight = Math.max(root.minPanelHeight,
                    Math.min(root.maxBodyHeight, root.parent.height - y - root.splitBarHeight))
            }
            onDoubleClicked: root.toggle()
        }

        // Свернуть / развернуть. В свёрнутом виде остаётся только эта полоска
        Rectangle {
            id: toggleButton
            width: 30
            height: 16
            radius: 4
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            color: toggleMouse.pressed ? "#0e639c" : toggleMouse.containsMouse ? "#4a4d52" : Theme.control

            Text {
                anchors.centerIn: parent
                text: root.collapsed ? "▴" : "▾"
                color: "#ffffff"
                font.pixelSize: Theme.fs(12)
            }

            MouseArea {
                id: toggleMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.toggle()
            }

            ToolTip {
                visible: toggleMouse.containsMouse
                delay: 500
                text: root.collapsed ? qsTr("Развернуть панель") : qsTr("Свернуть панель")
            }
        }
    }

    // --- НИЖНИЙ БЛОК: кнопки слева, SQL-запрос и ответ справа ---
    Item {
        id: body
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: splitBar.bottom
        height: root.bodyHeight
        visible: height > 0.5
        clip: true

        // Содержимое не сжимается вместе с блоком, а просто обрезается
        Item {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: Math.max(body.height, root.minPanelHeight)

            Rectangle {
                id: buttonsBlock
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: root.buttonsWidth
                color: Theme.card
                radius: 8
                border.width: 1
                border.color: Theme.border

                Loader {
                    anchors.fill: parent
                    anchors.margins: 8
                    sourceComponent: root.buttons
                }
            }

            // Поле ответа: ошибка запроса, сообщение об успехе или OK
            Rectangle {
                id: errorBox
                anchors.left: buttonsBlock.right
                anchors.leftMargin: 8
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 56
                color: Theme.workspace
                radius: 8
                border.width: 1
                border.color: Theme.border
                clip: true

                ScrollView {
                    id: errorScroll
                    anchors.fill: parent
                    anchors.margins: 2

                    TextArea {
                        width: errorScroll.availableWidth
                        readOnly: true
                        wrapMode: TextArea.Wrap
                        selectByMouse: true
                        text: root.errorMessage !== "" ? root.errorMessage
                            : root.infoMessage !== "" ? root.infoMessage : "OK"
                        color: root.errorMessage !== "" ? "#f48771" : Theme.success
                        selectionColor: "#264f78"
                        font.family: "Consolas"
                        font.pixelSize: Theme.fs(13)
                        background: null
                    }
                }
            }

            // Поле SQL-запроса (как консоль): занимает всё место над ответом
            Rectangle {
                anchors.left: buttonsBlock.right
                anchors.leftMargin: 8
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: errorBox.top
                anchors.bottomMargin: 8
                color: Theme.workspace
                radius: 8
                border.width: 1
                border.color: sqlInput.activeFocus ? "#0e639c" : Theme.border
                clip: true

                ScrollView {
                    id: sqlScroll
                    anchors.fill: parent
                    anchors.margins: 2

                    TextArea {
                        id: sqlInput
                        width: sqlScroll.availableWidth
                        wrapMode: TextArea.Wrap
                        selectByMouse: true
                        color: Theme.text
                        selectionColor: "#264f78"
                        font.family: "Consolas"
                        font.pixelSize: Theme.fs(14)
                        placeholderText: root.placeholder
                        placeholderTextColor: "#6a6a6a"
                        background: null

                        Keys.onPressed: (event) => {
                            if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                                    && (event.modifiers & Qt.ControlModifier)) {
                                root.runRequested()
                                event.accepted = true
                            }
                        }
                    }
                }
            }
        }
    }
}
