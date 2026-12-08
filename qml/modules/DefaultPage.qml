import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Gai

Page {
    id: defPage
    background: null // прозрачно: виден узор главного окна

    property string greeting: getGreeting()

    // Подсказки: слева действие, справа клавиши (каждая в своей плашке)
    readonly property var hints: [
        { label: qsTr("Открыть модуль"),       keys: [qsTr("Верхнее меню")] },
        { label: qsTr("Обновить справочник"),  keys: ["F5"] },
        { label: qsTr("Сменить пароль"),       keys: [qsTr("Меню пользователя")] },
        { label: qsTr("Закрыть меню"),         keys: ["Esc"] }
    ]

    // Функция для определения времени суток
    function getGreeting() {
        const hour = new Date().getHours()
        if (hour >= 5 && hour < 12) return qsTr("Доброе утро")
        if (hour >= 12 && hour < 18) return qsTr("Добрый день")
        return qsTr("Добрый вечер")
    }

    // Приветствие меняется, даже если приложение открыто долго
    Timer {
        interval: 60000
        running: defPage.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: defPage.greeting = defPage.getGreeting()
    }

    // ГЛАВНЫЙ КОНТЕЙНЕР
    ColumnLayout {
        anchors.centerIn: parent
        width: Math.min(defPage.width - 40, 520)
        spacing: 0

        // --- ЛОГОТИП ---
        Image {
            readonly property int side: Math.max(96, Math.min(180, Math.min(defPage.width, defPage.height) * 0.3))

            source: "../images/icons/welcome_logo.svg"
            sourceSize: Qt.size(side, side)
            Layout.preferredWidth: side
            Layout.preferredHeight: side
            Layout.alignment: Qt.AlignHCenter
        }

        // --- ПРИВЕТСТВИЕ ---
        Text {
            text: defPage.greeting + ", " + (Authorization.currentLogin || qsTr("Пользователь")) + "!"
            textFormat: Text.PlainText
            color: Theme.text
            font.pixelSize: Theme.fs(24)
            font.weight: Font.Light
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignHCenter
            Layout.fillWidth: true
            Layout.topMargin: 20
            Layout.bottomMargin: 28
        }

        // --- ПОДСКАЗКИ (как на пустом экране VSCode) ---
        Column {
            id: hintColumn
            spacing: 10
            Layout.fillWidth: true

            Repeater {
                model: defPage.hints

                // Две равные половины: подписи прижаты к центру справа, клавиши - слева
                delegate: Item {
                    id: hintRow
                    required property var modelData

                    width: hintColumn.width
                    height: 24

                    Text {
                        anchors.right: parent.horizontalCenter
                        anchors.rightMargin: 8
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        horizontalAlignment: Text.AlignRight
                        elide: Text.ElideRight
                        text: hintRow.modelData.label
                        color: Theme.textMuted
                        font.pixelSize: Theme.fs(13)
                    }

                    Row {
                        anchors.left: parent.horizontalCenter
                        anchors.leftMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        Repeater {
                            model: hintRow.modelData.keys

                            delegate: Rectangle {
                                required property string modelData

                                width: keyText.implicitWidth + 14
                                height: 22
                                radius: 4
                                color: "#2b2b2d"
                                border.color: Theme.border
                                border.width: 1

                                Text {
                                    id: keyText
                                    anchors.centerIn: parent
                                    text: parent.modelData
                                    color: "#b4b4b4"
                                    font.pixelSize: Theme.fs(12)
                                    font.family: "Consolas"
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
