import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Gai

// Окно смены пароля: старый и новый пароль.
// controller - ChangePasswordBackend из MAIN.dll (функция ChangePassword): сам проверяет старый
// пароль и записывает хеш нового; результат - сигнал passwordChanged() или текст в errorText.
// Меняется пароль текущего пользователя (Authorization.currentLogin).
Page {
    id: frame
    property var controller

    background: null // прозрачно: виден узор рабочей области

    property string successText: ""
    readonly property bool busy: controller ? controller.busy : false
    readonly property bool allowed: controller ? controller.canChange : false
    readonly property string errorText: controller ? controller.errorText : ""
    readonly property bool canSubmit: allowed && !busy
                                      && oldInput.text !== "" && newInput.text !== ""

    function submit() {
        if (!canSubmit)
            return
        successText = ""
        controller.changePassword(Authorization.currentLogin, oldInput.text, newInput.text)
    }

    Connections {
        target: frame.controller
        function onPasswordChanged() {
            oldInput.clear()
            newInput.clear()
            frame.successText = qsTr("Пароль успешно изменён")
            oldInput.forceActiveFocus()
        }
    }

    Rectangle {
        id: card
        anchors.centerIn: parent
        width: Math.min(420, frame.width - 32)
        height: column.implicitHeight + 40
        color: Theme.card
        radius: 10
        border.width: 1
        border.color: Theme.border

        ColumnLayout {
            id: column
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 20
            spacing: 12

            Text {
                text: qsTr("Смена пароля")
                color: Theme.text
                font.pixelSize: Theme.fs(18)
                font.bold: true
                Layout.fillWidth: true
            }
            Text {
                text: qsTr("Пользователь: %1").arg(Authorization.currentLogin)
                textFormat: Text.PlainText
                color: Theme.textMuted
                font.pixelSize: Theme.fs(13)
                elide: Text.ElideRight
                Layout.fillWidth: true
            }

            Text {
                text: qsTr("Старый пароль")
                color: Theme.textMuted
                font.pixelSize: Theme.fs(13)
                Layout.topMargin: 4
            }
            TextField {
                maximumLength: 64
                id: oldInput
                Layout.fillWidth: true
                Layout.preferredHeight: 34
                enabled: frame.allowed && !frame.busy
                echoMode: showPasswords.checked ? TextInput.Password : TextInput.Normal
                color: Theme.text
                selectionColor: "#264f78"
                selectByMouse: true
                font.pixelSize: Theme.fs(14)
                leftPadding: 10
                rightPadding: 10
                verticalAlignment: TextInput.AlignVCenter
                KeyNavigation.tab: newInput
                onAccepted: newInput.forceActiveFocus()
                onTextEdited: frame.successText = ""
                Component.onCompleted: forceActiveFocus()
                background: Rectangle {
                    radius: 6
                    color: Theme.workspace
                    border.width: 1
                    border.color: oldInput.activeFocus ? "#0e639c" : Theme.border
                }
            }

            Text {
                text: qsTr("Новый пароль")
                color: Theme.textMuted
                font.pixelSize: Theme.fs(13)
            }
            TextField {
                maximumLength: 64
                id: newInput
                Layout.fillWidth: true
                Layout.preferredHeight: 34
                enabled: frame.allowed && !frame.busy
                echoMode: showPasswords.checked ? TextInput.Password : TextInput.Normal
                color: Theme.text
                selectionColor: "#264f78"
                selectByMouse: true
                font.pixelSize: Theme.fs(14)
                leftPadding: 10
                rightPadding: 10
                verticalAlignment: TextInput.AlignVCenter
                onAccepted: frame.submit()
                onTextEdited: frame.successText = ""
                background: Rectangle {
                    radius: 6
                    color: Theme.workspace
                    border.width: 1
                    border.color: newInput.activeFocus ? "#0e639c" : Theme.border
                }
            }

            RowLayout {
                Layout.fillWidth: true
                CheckBox {
                    id: showPasswords
                    checked: true
                    text: qsTr("Скрыть пароль")

                    indicator: Rectangle {
                            implicitWidth: 18
                            implicitHeight: 18
                            x: showPasswords.leftPadding
                            y: (showPasswords.height - height) / 2
                            radius: 4
                            color: Theme.topBar
                            border.color: showPasswords.checked ? "#229ED9" : Theme.border
                            border.width: 1

                            Rectangle {
                                anchors.centerIn: parent
                                width: 10
                                height: 10
                                radius: 2
                                color: "#229ED9"
                                visible: showPasswords.checked
                            }
                        }

                    contentItem: Text {
                            text: showPasswords.text
                            color: Theme.textDisabled
                            font.pixelSize: Theme.fs(16)
                            verticalAlignment: Text.AlignVCenter
                            leftPadding: showPasswords.indicator.width + 5
                        }
                }
            }


            // Результат: ошибка красным, успех зелёным
            Text {
                visible: text !== ""
                text: !frame.allowed ? qsTr("Недостаточно прав для смены пароля")
                    : frame.errorText !== "" ? frame.errorText
                    : frame.successText
                color: (!frame.allowed || frame.errorText !== "") ? "#f48771" : Theme.success
                font.pixelSize: Theme.fs(13)
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }

            PanelButton {
                text: frame.busy ? qsTr("Проверка…") : qsTr("Сменить пароль")
                accent: "#0e639c"
                enabled: frame.canSubmit
                Layout.preferredHeight: 34
                onClicked: frame.submit()
            }
        }
    }
}
