import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Shapes
import Gai

// Страница авторизации
Page {
    id: authFrame

    property int idExecutePassword: 0
    property int idConnection: 0

    // Первое подключение - когда включаем приложение
    Component.onCompleted:  {
        mainFrame.title = qsTr("АИС ГАИ - Авторизация")
        mainFrame.minimumHeight = 400
        mainFrame.minimumWidth = 350
        statusConnFrame.visible = true
        statusConnFrame.setText = qsTr("Подключение...")
    }

    // Когда возвращаемся из настроек
    StackView.onActivating: {
        mainFrame.title = qsTr("АИС ГАИ - Авторизация")
        mainFrame.minimumHeight = 400
        mainFrame.minimumWidth = 350
        statusConnFrame.visible = true
        statusConnFrame.setText = qsTr("Подключение...")
    }

    Timer {
        id: hideStatusTimer
        interval: 3000
        repeat: false
        onTriggered: statusConnFrame.visible = false
    }

    Timer {
        interval: 3000
        repeat: true
        onTriggered: Authorization.initConnectionAsync()
        running: authFrame.visible
    }

    Connections {
        target: Authorization
        property bool firstQuery: false
        property bool secondQuery: false
        property int idExecuteMenuList: 0
        property int idExecuteRights: 0
        property int idExecuteSettings: 0
        property bool thirdQuery: false   // настройки пользователя получены (или не удалось - берём по умолчанию)
        property bool lastSignalSuccess: false

        function onConnectionSuccess() {
            if(!lastSignalSuccess) {
                statusConnFrame.setText = qsTr("Подключено")
                statusConnFrame.isOnline = true
                hideStatusTimer.restart()
                lastSignalSuccess=true
            }
        }

        function onConnectionFailed(error) {
            lastSignalSuccess = false
            statusConnFrame.setText = qsTr("Переподключение...")
            statusConnFrame.isOnline = false
            statusConnFrame.visible = true
        }

        function onQueryFinished(requestId, data) {
            switch (requestId)
            {
            case idExecutePassword:
                var hashFromDb = data?.[0]?.password ?? ""
                loginBtn.isProcessing = false
                switch (Authorization.authorize(password.text, hashFromDb))
                {
                case 0:
                    // Загружаем описание меню
                    idExecuteMenuList = Authorization.takeMenuList()
                    // Загружаем права доступа.
                    idExecuteRights = Authorization.takeRights({":login" : login.text} )
                    // Загружаем настройки пользователя (язык, тема и т.д.)
                    idExecuteSettings = Authorization.takeSettings({":login" : login.text})
                    break
                case 1:
                    errorLabel.text = qsTr("Неверный логин")
                    errorLabel.visible = true
                    break
                case 2:
                    errorLabel.text = qsTr("Неверный пароль")
                    errorLabel.visible = true
                    forgotPasswordLink.visible = true
                    break
                case 3:
                    errorLabel.text = qsTr("Учетная запись заблокирована")
                    errorLabel.visible = true
                    break
                case 4:
                    errorLabel.text = qsTr("Ошибка сервера")
                    errorLabel.visible = true
                    break
                default:
                    errorLabel.text = qsTr("Неизвестная ошибка авторизации")
                    errorLabel.visible = true
                    break
                }
            break
            case idExecuteMenuList:
                Authorization.setMenuList(data)
                firstQuery = true
                if (secondQuery && thirdQuery){
                    mainStack.replace("General.qml")
                }
                break
            case idExecuteRights:
                Authorization.setRights(data)
                secondQuery = true
                if (firstQuery && thirdQuery){
                    mainStack.replace("General.qml")
                }
                break
            case idExecuteSettings:
                // setSettings применяет язык (QTranslator + retranslate) до открытия главного окна
                Authorization.setSettings(data)
                Theme.setMode(Authorization.theme)
                Theme.setFontSize(Authorization.fontSize)
                thirdQuery = true
                if (firstQuery && secondQuery){
                    mainStack.replace("General.qml")
                }
                break
            }
        }

        function onQueryError(requestId, error) {
            // Не удалось получить настройки - это не причина отказывать во входе:
            // входим с настройками по умолчанию
            if (requestId === idExecuteSettings && idExecuteSettings !== 0) {
                Authorization.setSettings([])
                Theme.setMode(Authorization.theme)
                Theme.setFontSize(Authorization.fontSize)
                thirdQuery = true
                if (firstQuery && secondQuery)
                    mainStack.replace("General.qml")
                return
            }
            switch(requestId){
            default:
                errorLabel.visible = true
                errorLabel.text = error
                loginBtn.isProcessing = false
            }
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // ЛЕВАЯ ЧАСТЬ
        Rectangle {
            id: leftPanel
            Layout.fillHeight: true
            Layout.preferredWidth: (authFrame.width < 600 || authFrame.height < 350) ? 0 : authFrame.width * 0.6
            color: Theme.workspace
            clip: true

            Rectangle {
                id: rotatingBox
                width: parent.width * 1.7
                height: parent.height * 1.7
                anchors.centerIn: parent
                color: "transparent"

                // Эти значения всегда от 0.0 до 1.0
                property real cX_percent: 0.3
                property real cY_percent: 0.6
                property real fX_percent: 0.3
                property real fY_percent: 0.6

                Shape {
                    anchors.fill: parent
                    ShapePath {
                        fillGradient: RadialGradient {
                            centerX: rotatingBox.width * rotatingBox.cX_percent
                            centerY: rotatingBox.height * rotatingBox.cY_percent
                            centerRadius: rotatingBox.width > rotatingBox.height ?
                                              rotatingBox.width : rotatingBox.height
                            focalX: rotatingBox.width * rotatingBox.fX_percent
                            focalY: rotatingBox.height * rotatingBox.fY_percent
                            GradientStop { position: 0.0; color: "#9000ff" }
                            GradientStop { position: 1.0; color: "#00c4ff" }
                        }
                        // Круг рисуем всегда по центру
                        PathAngleArc {
                            property double rXY: rotatingBox.width > rotatingBox.height ?
                                        rotatingBox.width * 0.5 : rotatingBox.height * 0.5
                            centerX: rotatingBox.width * 0.5
                            centerY: rotatingBox.height * 0.5
                            radiusX: rXY
                            radiusY: rXY
                            startAngle: 0
                            sweepAngle: 360
                        }
                    }
                }

                // 1. Вращение (остается без изменений)
                RotationAnimation on rotation {
                    from: 0; to: 360; duration: 6000; loops: Animation.Infinite; running: true
                }
                // 2. Анимация центра X
                SequentialAnimation on cX_percent {
                    loops: Animation.Infinite; running: true
                    NumberAnimation { from: 0.3; to: 0.5; duration: 7000; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 0.5; to: 0.3; duration: 5000; easing.type: Easing.InOutSine }
                }
                // 3. Анимация центра Y
                SequentialAnimation on cY_percent {
                    loops: Animation.Infinite; running: true
                    NumberAnimation { from: 0.6; to: 0.9; duration: 4000; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 0.9; to: 0.2; duration: 8000; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 0.2; to: 0.6; duration: 5000; easing.type: Easing.InOutSine }
                }
                // 4. Анимация фокуса X
                SequentialAnimation on fX_percent {
                    loops: Animation.Infinite; running: true
                    NumberAnimation { from: 0.3; to: 0.5; duration: 7000; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 0.5; to: 0.3; duration: 5000; easing.type: Easing.InOutSine }
                }
                // 5. Анимация фокуса Y
                SequentialAnimation on fY_percent {
                    loops: Animation.Infinite; running: true
                    NumberAnimation { from: 0.6; to: 0.9; duration: 4000; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 0.9; to: 0.2; duration: 8000; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 0.2; to: 0.6; duration: 5000; easing.type: Easing.InOutSine }
                }
            }

            Image {
                id: logoImage
                source: AppSettings.loginImagePath
                width: parent.width < parent.height ? parent.width * 0.8 : parent.height * 0.8
                height: width
                fillMode: Image.PreserveAspectFit
                // Центрируем по горизонтали
                anchors.horizontalCenter: parent.horizontalCenter
                property real floatOffset: 0
                y: (parent.height - logoImage.height) / 2 + floatOffset

                SequentialAnimation on floatOffset {
                    loops: Animation.Infinite
                    running: true
                    NumberAnimation {
                        from: 0; to: -15;
                        duration: 1500; easing.type: Easing.InOutSine
                    }
                    NumberAnimation {
                        from: -15; to: 0;
                        duration: 1500; easing.type: Easing.InOutSine
                    }
                }

                visible: leftPanel.width > 0
            }

            Rectangle {
                width: 4
                height: parent.height
                anchors.right: parent.right // Прижат к правому краю
                visible: leftPanel.width > 0 // Скрываем, если панель исчезла
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: "transparent" }
                    GradientStop { position: 0.5; color: "#229ED9" } // фирменный акцент
                    GradientStop { position: 1.0; color: "transparent" }
                }
            }
        }

        // ПРАВАЯ ЧАСТЬ
        Rectangle {
            Layout.fillHeight: true
            Layout.fillWidth: true
            color: Theme.card

            ColumnLayout {
                id: loginForm
                anchors.centerIn: parent
                Layout.fillWidth: true
                spacing: 25
                property double tfWidht: authFrame.width < 600 ?
                    authFrame.width * 0.75 : authFrame.width * 0.32
                width: tfWidht

                Label {
                    text: qsTr("Авторизация")
                    color: Theme.text
                    Layout.alignment: Qt.AlignHCenter
                    font.pixelSize: Theme.fs(22)
                    font.bold: true
                }

                TextField {
                    id: login
                    Layout.fillWidth: true
                    Layout.preferredHeight: 40
                    font.pixelSize: Theme.fs(18)
                    maximumLength: 50
                    placeholderText: "login"
                    placeholderTextColor: Theme.textDisabled
                    text: "admin"
                    color: Theme.text
                    verticalAlignment: TextInput.AlignVCenter
                    selectionColor: Theme.accent
                    background: Rectangle {
                        color: Theme.inputBg
                        radius: 7
                        border.color: login.activeFocus ? Theme.accent : Theme.border
                        border.width: 1
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    TextField {
                        id: password
                        Layout.fillWidth: true
                        Layout.preferredHeight: 40
                        maximumLength: 50
                        font.pixelSize: Theme.fs(18)
                        placeholderText: "password"
                        placeholderTextColor: Theme.textDisabled
                        text: "12345"
                        color: Theme.text
                        verticalAlignment: TextInput.AlignVCenter
                        selectionColor: Theme.accent
                        echoMode: showPassword.checked ? TextInput.Password : TextInput.Normal
                        background: Rectangle {
                            color: Theme.inputBg
                            radius: 7
                            border.color: password.activeFocus ? Theme.accent : Theme.border
                            border.width: 1
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 5

                        Text {
                            id: errorLabel
                            visible: false
                            text: ""
                            color: Theme.danger
                            font.pixelSize: Theme.fs(16)
                            Layout.alignment: Qt.AlignRight
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                        }

                        Text {
                            id: forgotPasswordLink
                            visible: false
                            text: qsTr("Восстановить")
                            color: mouseArea.containsMouse ? Theme.accentHover : Theme.accent
                            font.pixelSize: Theme.fs(16)
                            font.underline: mouseArea.containsMouse
                            Layout.alignment: Qt.AlignRight
                            Behavior on color {
                                ColorAnimation { duration: 150 }
                            }
                            MouseArea {
                                id: mouseArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    mainStack.push("RecoveryPassword.qml")
                                }
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        CheckBox {
                            id: showPassword
                            checked: true
                            text: qsTr("Скрыть пароль")

                            indicator: Rectangle {
                                implicitWidth: 18
                                implicitHeight: 18
                                x: showPassword.leftPadding
                                y: (showPassword.height - height) / 2
                                radius: 4
                                color: Theme.inputBg
                                border.color: showPassword.checked ? Theme.accent : Theme.border
                                border.width: 1

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 10
                                    height: 10
                                    radius: 2
                                    color: Theme.accent
                                    visible: showPassword.checked
                                }
                            }

                            contentItem: Text {
                                text: showPassword.text
                                color: Theme.text
                                font.pixelSize: Theme.fs(16)
                                verticalAlignment: Text.AlignVCenter
                                leftPadding: showPassword.indicator.width + 5
                            }
                        }
                    }
                }

                Button {
                    id: loginBtn
                    property bool isProcessing: false
                    text: isProcessing ? qsTr("Вход...") : qsTr("Войти")
                    Layout.preferredWidth: parent.tfWidht * 0.7
                    Layout.preferredHeight: 45
                    Layout.alignment: Qt.AlignCenter
                    enabled: !isProcessing
                    font.pixelSize: Theme.fs(18)

                    background: Rectangle {
                        color: loginBtn.down
                                 ? Theme.accentHover
                                 : (loginBtn.enabled ? "#229ED9" : Theme.panel) // фирменный акцент
                        radius: 10
                    }

                    contentItem: Text {
                        text: parent.text
                        color: loginBtn.enabled ? Theme.onaccent : Theme.textDisabled
                        font: parent.font
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }

                    onClicked: {
                        forgotPasswordLink.visible = false
                        errorLabel.visible = false
                        errorLabel.text = ""

                        if (login.text.trim() === "") {
                            errorLabel.text = qsTr("Введите логин.")
                            errorLabel.visible = true
                            login.forceActiveFocus() // Ставим курсор в поле логина
                            return
                        }
                        if (password.text === "") {
                            errorLabel.text = qsTr("Введите пароль.")
                            errorLabel.visible = true
                            forgotPasswordLink.visible = true
                            password.forceActiveFocus()
                            return
                        }

                        loginBtn.isProcessing = true
                        idExecutePassword = Authorization.takePassword({":login" : login.text})
                    }
                }
            }

            // Полоса соцсетей
            Rectangle {
                width: parent.width
                height: 40
                anchors.bottom: parent.bottom
                color: Theme.card

                RowLayout {
                    id: linksLayout
                    anchors.centerIn: parent
                    spacing: 20

                    property var socialIcons: [
                        { icon: "vk.svg",       url: "https://vk.com/1beresnev1" },
                        { icon: "telegram.svg", url: "https://t.me/alcomarket25" },
                        { icon: "github.svg",   url: "https://github.com/URETHZ" },
                        { icon: "tiktok.svg",   url: "https://example.com" }
                    ]

                    Repeater {
                        model: linksLayout.socialIcons
                        delegate: Item {
                            width: 20
                            height: 20

                            HoverHandler {
                                id: hover
                            }

                            Image {
                                id: iconImage
                                source: "images/icons/" + modelData.icon
                                anchors.fill: parent
                                fillMode: Image.PreserveAspectFit
                                scale: hover.hovered ? 1.2 : 1.0
                                opacity: hover.hovered ? 1.0 : 0.8
                                Behavior on scale {
                                    NumberAnimation { duration: 200; easing.type: Easing.OutBack }
                                }
                                Behavior on opacity {
                                    NumberAnimation { duration: 200; easing.type: Easing.OutBack }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    Qt.openUrlExternally(modelData.url)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Item {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.margins: 10
        width: 35
        height: 35

        HoverHandler {
            id: hoverSettings
        }

        Image {
            id: settingsIcon
            source: "images/icons/settings_icon.svg"
            anchors.fill: parent
            opacity: hoverSettings.hovered ? 1 : 0.7
            fillMode: Image.PreserveAspectFit
            scale: hoverSettings.hovered ? 1.1 : 1.0

            Behavior on scale {
                NumberAnimation { duration: 200; easing.type: Easing.OutBack }
            }
            Behavior on opacity {
                NumberAnimation { duration: 200; easing.type: Easing.OutBack }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                mainStack.push("SettingsAuthFrame.qml")
            }
        }
    }

    Rectangle {
        id: statusConnFrame
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 5
        z: 10
        visible: false
        radius: height / 2
        color: isOnline ? Qt.alpha(Theme.success, 0.5) : Qt.alpha(Theme.danger, 0.5)
        property bool isOnline: false
        property string setText: qsTr("Статус подключения")
        readonly property real hPadding: 30
        readonly property real maxWidth: parent.width * 0.7

        width: Math.min(metrics.width + 5 + hPadding, maxWidth)
        implicitHeight: label.implicitHeight + 14
        height: implicitHeight

        Behavior on width {
            NumberAnimation { duration: 50; easing.type: Easing.OutCubic }
        }

        // измеряет ширину текста в одну строку, без переноса
        TextMetrics {
            id: metrics
            font: label.font
            text: statusConnFrame.setText
        }

        Text {
            id: label
            anchors.centerIn: parent
            width: parent.width - statusConnFrame.hPadding
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignHCenter
            font.pixelSize: Theme.fs(14)
            color: Theme.text
            text: statusConnFrame.setText
        }
    }
}