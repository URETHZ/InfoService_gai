import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Gai

// Страница восстановления пароля через 2FA (TOTP).
// Доступна только из LoginScreen (mainStack.push).
Page {
    id: recoveryPage
    background: null

    StackView.onActivating: {
        mainFrame.title = qsTr("АИС ГАИ - Восстановление пароля")
        mainFrame.minimumHeight = 450
        mainFrame.minimumWidth = 500
    }

    Component.onCompleted: {
        mainFrame.title = qsTr("АИС ГАИ - Восстановление пароля")
        mainFrame.minimumHeight = 450
        mainFrame.minimumWidth = 500
    }

    // Общий фон
    Rectangle {
        anchors.fill: parent
        color: Theme.workspace
    }

    // Центральная карточка
    Rectangle {
        id: card
        anchors.centerIn: parent
        width: Math.min(parent.width - 60, 480)
        height: Math.min(parent.height - 60, 380)
        color: Theme.card
        radius: Theme.radiusCard
        border.width: 1
        border.color: Theme.border
        clip: true

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 24
            spacing: 16

            // Заголовок с акцентной полосой
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                RowLayout {
                    spacing: 8
                    Rectangle { width: 3; height: 20; radius: 1.5; color: Theme.accent }
                    Text {
                        text: qsTr("Восстановление пароля")
                        color: Theme.text
                        font.pixelSize: Theme.fs(18)
                        font.bold: true
                    }
                }
                Text {
                    text: qsTr("Через двухфакторную аутентификацию")
                    color: Theme.textMuted
                    font.pixelSize: Theme.fs(12)
                }
            }

            // Индикатор шагов (точки)
            Row {
                Layout.alignment: Qt.AlignHCenter
                spacing: 8
                Repeater {
                    model: 3
                    delegate: Rectangle {
                        required property int index
                        width: 8; height: 8; radius: 4
                        color: index === RecoveryPassword.step ? Theme.accent : Theme.border
                        Behavior on color { ColorAnimation { duration: 200 } }
                    }
                }
            }

            // Контент в зависимости от шага
            StackLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                currentIndex: RecoveryPassword.step

                // ШАГ 0: ввод логина
                ColumnLayout {
                    spacing: 12
                    Text {
                        text: qsTr("Введите логин пользователя")
                        color: Theme.text
                        font.pixelSize: Theme.fs(14)
                        wrapMode: Text.Wrap
                        Layout.fillWidth: true
                    }
                    TextField {
                        id: loginField
                        Layout.fillWidth: true
                        Layout.preferredHeight: 38
                        font.pixelSize: Theme.fs(14)
                        placeholderText: "login"
                        placeholderTextColor: Theme.textDisabled
                        color: Theme.text
                        selectionColor: Theme.accent
                        background: Rectangle {
                            color: Theme.inputBg
                            radius: Theme.radiusControl
                            border.width: 1
                            border.color: loginField.activeFocus ? Theme.accent : Theme.border
                        }
                        onAccepted: RecoveryPassword.startRecovery(text)
                    }
                    Item { Layout.fillHeight: true }
                    PanelButton {
                        text: qsTr("Далее")
                        accent: Theme.accent
                        Layout.fillWidth: false
                        Layout.preferredWidth: 120
                        Layout.preferredHeight: 36
                        Layout.alignment: Qt.AlignRight
                        enabled: loginField.text.trim() !== "" && !RecoveryPassword.busy
                        onClicked: RecoveryPassword.startRecovery(loginField.text)
                    }
                }

                // ШАГ 1: ввод кода 2FA
                ColumnLayout {
                    spacing: 12
                    Text {
                        text: qsTr("Введите код из Google Authenticator")
                        color: Theme.text
                        font.pixelSize: Theme.fs(14)
                        wrapMode: Text.Wrap
                        Layout.fillWidth: true
                    }
                    TextField {
                        id: codeField
                        Layout.fillWidth: true
                        Layout.preferredHeight: 38
                        font.pixelSize: Theme.fs(18)
                        font.letterSpacing: 3
                        maximumLength: 6
                        placeholderText: "000000"
                        placeholderTextColor: Theme.textDisabled
                        color: Theme.text
                        selectionColor: Theme.accent
                        horizontalAlignment: TextInput.AlignHCenter
                        inputMethodHints: Qt.ImhDigitsOnly
                        validator: RegularExpressionValidator { regularExpression: /[0-9]{0,6}/ }
                        background: Rectangle {
                            color: Theme.inputBg
                            radius: Theme.radiusControl
                            border.width: 1
                            border.color: codeField.activeFocus ? Theme.accent : Theme.border
                        }
                        onAccepted: RecoveryPassword.verifyCode(text)
                        Component.onCompleted: forceActiveFocus()
                    }
                    Item { Layout.fillHeight: true }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        PanelButton {
                            text: qsTr("Назад")
                            accent: Theme.panel
                            textColor: Theme.text
                            Layout.fillWidth: false
                            Layout.preferredWidth: 100
                            Layout.preferredHeight: 36
                            onClicked: RecoveryPassword.reset()
                        }
                        Item { Layout.fillWidth: true }
                        PanelButton {
                            text: qsTr("Подтвердить")
                            accent: Theme.accent
                            Layout.fillWidth: false
                            Layout.preferredWidth: 130
                            Layout.preferredHeight: 36
                            enabled: codeField.text.length === 6 && !RecoveryPassword.busy
                            onClicked: RecoveryPassword.verifyCode(codeField.text)
                        }
                    }
                }

                // ШАГ 2: ввод нового пароля
                ColumnLayout {
                    spacing: 12
                    Text {
                        text: qsTr("Введите новый пароль")
                        color: Theme.text
                        font.pixelSize: Theme.fs(14)
                        wrapMode: Text.Wrap
                        Layout.fillWidth: true
                    }
                    TextField {
                        id: newPassField
                        Layout.fillWidth: true
                        Layout.preferredHeight: 38
                        font.pixelSize: Theme.fs(14)
                        placeholderText: qsTr("Новый пароль (мин. 6 символов)")
                        placeholderTextColor: Theme.textDisabled
                        color: Theme.text
                        selectionColor: Theme.accent
                        echoMode: TextInput.Password
                        background: Rectangle {
                            color: Theme.inputBg
                            radius: Theme.radiusControl
                            border.width: 1
                            border.color: newPassField.activeFocus ? Theme.accent : Theme.border
                        }
                        onAccepted: RecoveryPassword.setNewPassword(text)
                    }
                    TextField {
                        id: confirmPassField
                        Layout.fillWidth: true
                        Layout.preferredHeight: 38
                        font.pixelSize: Theme.fs(14)
                        placeholderText: qsTr("Повторите пароль")
                        placeholderTextColor: Theme.textDisabled
                        color: Theme.text
                        selectionColor: Theme.accent
                        echoMode: TextInput.Password
                        background: Rectangle {
                            color: Theme.inputBg
                            radius: Theme.radiusControl
                            border.width: 1
                            border.color: confirmPassField.activeFocus ? Theme.accent : Theme.border
                        }
                        onAccepted: {
                            if (newPassField.text === confirmPassField.text)
                                RecoveryPassword.setNewPassword(newPassField.text)
                            else
                                errorLabel.text = qsTr("Пароли не совпадают")
                        }
                    }
                    Item { Layout.fillHeight: true }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        PanelButton {
                            text: qsTr("Назад")
                            accent: Theme.panel
                            textColor: Theme.text
                            Layout.fillWidth: false
                            Layout.preferredWidth: 100
                            Layout.preferredHeight: 36
                            onClicked: RecoveryPassword.reset()
                        }
                        Item { Layout.fillWidth: true }
                        PanelButton {
                            text: qsTr("Сменить пароль")
                            accent: Theme.accent
                            Layout.fillWidth: false
                            Layout.preferredWidth: 150
                            Layout.preferredHeight: 36
                            enabled: newPassField.text.length >= 6
                                     && newPassField.text === confirmPassField.text
                                     && !RecoveryPassword.busy
                            onClicked: RecoveryPassword.setNewPassword(newPassField.text)
                        }
                    }
                }

                // ШАГ 3: успех
                ColumnLayout {
                    spacing: 16
                    Item { Layout.fillHeight: true }
                    Text {
                        text: "✓"
                        color: Theme.success
                        font.pixelSize: Theme.fs(48)
                        Layout.alignment: Qt.AlignHCenter
                    }
                    Text {
                        text: qsTr("Пароль успешно изменён")
                        color: Theme.text
                        font.pixelSize: Theme.fs(16)
                        font.bold: true
                        Layout.alignment: Qt.AlignHCenter
                    }
                    Text {
                        text: qsTr("Теперь вы можете войти с новым паролем")
                        color: Theme.textMuted
                        font.pixelSize: Theme.fs(13)
                        Layout.alignment: Qt.AlignHCenter
                        wrapMode: Text.Wrap
                    }
                    Item { Layout.fillHeight: true }
                    PanelButton {
                        text: qsTr("Вернуться к входу")
                        accent: Theme.accent
                        Layout.fillWidth: false
                        Layout.preferredWidth: 180
                        Layout.preferredHeight: 36
                        Layout.alignment: Qt.AlignHCenter
                        onClicked: {
                            RecoveryPassword.reset()
                            mainStack.pop()
                        }
                    }
                }
            }

            // Статусная строка (ошибки)
            Text {
                id: errorLabel
                visible: RecoveryPassword.errorText !== ""
                text: "● " + RecoveryPassword.errorText
                color: Theme.danger
                font.pixelSize: Theme.fs(12)
                wrapMode: Text.Wrap
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignHCenter
            }
        }
    }

    // Кнопка "Назад" в углу
    Rectangle {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.margins: 12
        width: 36; height: 36; radius: 8
        color: backHover.hovered ? Theme.hover : "transparent"
        border.width: backHover.hovered ? 1 : 0
        border.color: Theme.border

        Text {
            anchors.centerIn: parent
            text: "←"
            color: Theme.text
            font.pixelSize: Theme.fs(20)
        }

        HoverHandler { id: backHover; cursorShape: Qt.PointingHandCursor }
        MouseArea {
            anchors.fill: parent
            onClicked: {
                RecoveryPassword.reset()
                mainStack.pop()
            }
        }
        Behavior on color { ColorAnimation { duration: 140 } }
    }

    Connections {
        target: RecoveryPassword
        function onStepChanged() {
            if (RecoveryPassword.step === 1) codeField.forceActiveFocus()
            else if (RecoveryPassword.step === 2) newPassField.forceActiveFocus()
        }
    }
}