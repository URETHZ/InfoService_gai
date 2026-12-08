import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Gai

// Страница настроек авторизации (открывается до входа в систему)
Page {
    id: settingsFrame
    background: null // прозрачный фон

    property string okText: ""

    StackView.onActivating: {
        mainFrame.title = qsTr("АИС ГАИ - Настройки подключения")
        mainFrame.minimumHeight = 450
        mainFrame.minimumWidth = 700
    }

    Component.onCompleted: {
        mainFrame.title = qsTr("АИС ГАИ - Настройки подключения")
        mainFrame.minimumHeight = 450
        mainFrame.minimumWidth = 700
    }

    Timer {
        id: okTimer
        interval: 2500
        onTriggered: okText = ""
    }

    // Общий фон страницы
    Rectangle {
        anchors.fill: parent
        color: Theme.workspace
    }

    // Центральная карточка с настройками
    Rectangle {
        id: mainCard
        anchors.centerIn: parent
        width: Math.min(parent.width - 60, 720)
        height: Math.min(parent.height - 60, 440)
        color: Theme.card
        radius: Theme.radiusCard
        border.width: 1
        border.color: Theme.border
        clip: true

        RowLayout {
            anchors.fill: parent
            anchors.margins: 24
            spacing: 24

            // ======== ЛЕВАЯ КОЛОНКА: форма настроек ========
            ColumnLayout {
                Layout.fillHeight: true
                Layout.preferredWidth: 280
                spacing: 16

                // Заголовок с акцентной полосой
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    RowLayout {
                        spacing: 8
                        Rectangle { width: 3; height: 20; radius: 1.5; color: Theme.accent }
                        Text {
                            text: qsTr("Настройки подключения")
                            color: Theme.text
                            font.pixelSize: Theme.fs(18)
                            font.bold: true
                        }
                    }
                    Text {
                        text: qsTr("IP-адрес и порт сервера PostgreSQL")
                        color: Theme.textMuted
                        font.pixelSize: Theme.fs(12)
                        wrapMode: Text.Wrap
                        Layout.fillWidth: true
                    }
                }

                // Поле IP-адреса
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text {
                        text: qsTr("IP-адрес")
                        color: Theme.text
                        font.pixelSize: Theme.fs(13)
                        font.bold: true
                    }
                    TextField {
                        id: ip_address_field
                        Layout.fillWidth: true
                        Layout.preferredHeight: 38
                        font.pixelSize: Theme.fs(14)
                        maximumLength: 45 // IPv6 длиннее
                        placeholderText: "localhost"
                        placeholderTextColor: Theme.textDisabled
                        text: AppSettings.serverIp
                        color: Theme.text
                        selectionColor: Theme.accent
                        verticalAlignment: TextInput.AlignVCenter
                        background: Rectangle {
                            color: Theme.inputBg
                            radius: Theme.radiusControl
                            border.width: 1
                            border.color: ip_address_field.activeFocus ? Theme.accent : Theme.border
                        }
                    }
                }

                // Поле порта
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text {
                        text: qsTr("Порт")
                        color: Theme.text
                        font.pixelSize: Theme.fs(13)
                        font.bold: true
                    }
                    TextField {
                        id: port_field
                        Layout.fillWidth: true
                        Layout.preferredHeight: 38
                        font.pixelSize: Theme.fs(14)
                        maximumLength: 5
                        placeholderText: "5432"
                        placeholderTextColor: Theme.textDisabled
                        text: AppSettings.serverPort
                        validator: IntValidator { bottom: 1; top: 65535 }
                        color: Theme.text
                        selectionColor: Theme.accent
                        verticalAlignment: TextInput.AlignVCenter
                        background: Rectangle {
                            color: Theme.inputBg
                            radius: Theme.radiusControl
                            border.width: 1
                            border.color: port_field.activeFocus ? Theme.accent : Theme.border
                        }
                    }
                }

                // Распорка прижимает кнопку вниз
                Item { Layout.fillHeight: true }

                // Кнопка сохранить через PanelButton
                PanelButton {
                    text: qsTr("Сохранить")
                    accent: Theme.accent
                    Layout.fillWidth: false
                    Layout.preferredWidth: 150
                    Layout.preferredHeight: 36
                    Layout.alignment: Qt.AlignRight
                    onClicked: {
                        AppSettings.serverIp = ip_address_field.text.trim() === "" ? "localhost" : ip_address_field.text
                        AppSettings.serverPort = parseInt(port_field.text) || 5432
                        AppSettings.loginImagePath = imageSwitcher.images[imageSwitcher.currentIndex]
                        AppSettings.save()
                        okText = qsTr("Настройки сохранены")
                        okTimer.restart()
                    }
                }

                // Статусная строка
                Text {
                    visible: okText !== ""
                    text: "✓ " + okText
                    color: Theme.success
                    font.pixelSize: Theme.fs(12)
                    Layout.alignment: Qt.AlignRight
                    opacity: visible ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 200 } }
                }
            }

            // ======== ВЕРТИКАЛЬНЫЙ РАЗДЕЛИТЕЛЬ ========
            Rectangle {
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                color: Theme.separatorSoft
            }

            // ======== ПРАВАЯ КОЛОНКА: переключатель картинок ========
            ColumnLayout {
                Layout.fillHeight: true
                Layout.fillWidth: true
                spacing: 12

                Text {
                    text: qsTr("Фоновое изображение")
                    color: Theme.text
                    font.pixelSize: Theme.fs(14)
                    font.bold: true
                }
                Text {
                    text: qsTr("Выберите картинку для левой панели экрана авторизации")
                    color: Theme.textMuted
                    font.pixelSize: Theme.fs(12)
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }

                Item {
                    id: imageSwitcher
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    readonly property var images: Array.from({ length: 7 },
                        (_, i) => "images/authFrameImage/i" + (i + 1) + ".svg")
                    property int currentIndex: 0

                    function next() { currentIndex = (currentIndex + 1) % images.length }
                    function prev() { currentIndex = (currentIndex - 1 + images.length) % images.length }

                    // При открытии выбираем ту картинку, что сохранена в настройках
                    Component.onCompleted: {
                        let i = images.indexOf(AppSettings.loginImagePath)
                        if (i >= 0) currentIndex = i
                    }

                    // Запоминаем выбор (в файл он попадёт по кнопке "Сохранить")
                    onCurrentIndexChanged: AppSettings.loginImagePath = images[currentIndex]

                    // Рамка-контейнер для превью
                    Rectangle {
                        id: previewFrame
                        anchors.fill: parent
                        anchors.leftMargin: 50
                        anchors.rightMargin: 50
                        color: Theme.workspace
                        radius: Theme.radiusCard
                        border.width: 1
                        border.color: Theme.border
                        clip: true

                        Image {
                            id: preview
                            anchors.fill: parent
                            anchors.margins: 1
                            source: imageSwitcher.images[imageSwitcher.currentIndex]
                            fillMode: Image.PreserveAspectFit
                        }
                    }

                    // Кнопка влево (текстовая стрелка — адаптируется к теме)
                    Rectangle {
                        id: leftBtn
                        width: 36
                        height: 36
                        radius: 18
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        color: leftHover.hovered ? Theme.hover : Theme.panel
                        border.width: 1
                        border.color: leftHover.hovered ? Theme.borderStrong : Theme.border

                        Text {
                            anchors.centerIn: parent
                            text: "‹"
                            color: Theme.text
                            font.pixelSize: Theme.fs(22)
                            font.bold: true
                        }

                        HoverHandler { id: leftHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: imageSwitcher.prev() }
                        Behavior on color { ColorAnimation { duration: 140 } }
                        Behavior on border.color { ColorAnimation { duration: 140 } }
                    }

                    // Кнопка вправо
                    Rectangle {
                        id: rightBtn
                        width: 36
                        height: 36
                        radius: 18
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        color: rightHover.hovered ? Theme.hover : Theme.panel
                        border.width: 1
                        border.color: rightHover.hovered ? Theme.borderStrong : Theme.border

                        Text {
                            anchors.centerIn: parent
                            text: "›"
                            color: Theme.text
                            font.pixelSize: Theme.fs(22)
                            font.bold: true
                        }

                        HoverHandler { id: rightHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: imageSwitcher.next() }
                        Behavior on color { ColorAnimation { duration: 140 } }
                        Behavior on border.color { ColorAnimation { duration: 140 } }
                    }
                }

                // Индикатор позиции: точки
                Row {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 8
                    Repeater {
                        model: 7
                        delegate: Rectangle {
                            required property int index
                            width: 8
                            height: 8
                            radius: 4
                            color: index === imageSwitcher.currentIndex ? Theme.accent : Theme.border
                            Behavior on color { ColorAnimation { duration: 140 } }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: imageSwitcher.currentIndex = index
                            }
                        }
                    }
                }

                Text {
                    text: qsTr("%1 из %2").arg(imageSwitcher.currentIndex + 1).arg(imageSwitcher.images.length)
                    color: Theme.textMuted
                    font.pixelSize: Theme.fs(11)
                    Layout.alignment: Qt.AlignHCenter
                }
            }
        }
    }

    // ======== Кнопка «Назад» в верхнем левом углу окна ========
    Rectangle {
        id: backBtn
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.margins: 12
        width: 36
        height: 36
        radius: 8
        color: backHover.hovered ? Theme.hover : "transparent"
        border.width: backHover.hovered ? 1 : 0
        border.color: Theme.border

        Text {
            anchors.centerIn: parent
            text: "←"
            color: Theme.text
            font.pixelSize: Theme.fs(20)
        }

        HoverHandler {
            id: backHover
            cursorShape: Qt.PointingHandCursor
        }
        MouseArea {
            anchors.fill: parent
            onClicked: mainStack.pop()
        }
        Behavior on color { ColorAnimation { duration: 140 } }

        ToolTip {
            visible: backHover.hovered
            text: qsTr("Назад к авторизации")
            delay: 500
        }
    }
}