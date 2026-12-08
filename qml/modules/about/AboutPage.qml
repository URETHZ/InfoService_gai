import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Gai

// Страница «О программе» (MAIN.dll, функция About). controller - AboutBackend
Page {
    id: page
    property var controller

    background: null // прозрачно: виден узор рабочей области

    readonly property var rows: controller ? [
        { label: qsTr("Версия"),        value: controller.version },
        { label: qsTr("Сборка"),        value: controller.buildDate },
        { label: "Qt",            value: controller.qtVersion },
        { label: qsTr("Технологии"),    value: controller.technologies },
        { label: qsTr("Назначение"),    value: controller.author }
    ] : []

    // Скрытый помощник для копирования в буфер обмена
    TextArea {
        id: clipboardHelper
        visible: false
        selectByMouse: true

        function copyText(textToCopy) {
            text = textToCopy;
            selectAll();
            copy();
        }
    }

    // Обертка для обеспечения отступа от краев страницы (минимум 8px)
    Item {
        anchors.fill: parent
        anchors.margins: Theme.pageMargin

        Rectangle {
            id: card
            anchors.centerIn: parent
            width: Math.min(460, parent.width)
            // Высота карточки теперь четко зависит от контента + отступы 20px сверху и снизу
            height: column.implicitHeight + 30
            color: Theme.card
            radius: Theme.radiusCard
            border.width: 1
            border.color: Theme.border

            ColumnLayout {
                id: column
                // Убираем anchors.fill, чтобы не было циклической зависимости
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: 20
                spacing: 12

                Image {
                    source: "../../images/icons/welcome_logo.svg"
                    sourceSize: Qt.size(96, 96)
                    Layout.preferredWidth: 96
                    Layout.preferredHeight: 96
                    Layout.alignment: Qt.AlignHCenter
                }
                Text {
                    text: page.controller ? page.controller.appName : ""
                    textFormat: Text.PlainText
                    color: Theme.text
                    font.pixelSize: Theme.fs(22)
                    font.bold: true
                    Layout.alignment: Qt.AlignHCenter
                }
                Text {
                    text: page.controller ? page.controller.description : ""
                    textFormat: Text.PlainText
                    color: Theme.textMuted
                    font.pixelSize: Theme.fs(13)
                    wrapMode: Text.Wrap
                    horizontalAlignment: Text.AlignHCenter
                    Layout.fillWidth: true
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: Theme.border
                }

                Repeater {
                    model: page.rows
                    delegate: RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 12

                        Text {
                            text: modelData.label
                            color: Theme.textMuted
                            font.pixelSize: Theme.fs(13)
                            Layout.preferredWidth: 100
                            Layout.alignment: Qt.AlignTop
                        }
                        Text {
                            text: modelData.value
                            textFormat: Text.PlainText
                            color: Theme.text
                            font.pixelSize: Theme.fs(13)
                            wrapMode: Text.Wrap
                            Layout.fillWidth: true
                        }
                    }
                }

                // Кнопки внизу окна
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    Layout.topMargin: 8 // Дополнительный отступ перед кнопками

                    // Используем ваш шаблон PanelButton. Переопределяем ширину, чтобы они не растягивались
                    PanelButton {
                        text: qsTr("Копировать")
                        accent: Theme.accent
                        Layout.fillWidth: false
                        Layout.preferredWidth: 140
                        Layout.preferredHeight: 36

                        onClicked: {
                            const lines = page.rows.map(function(r) {
                                return r.label + ": " + r.value;
                            }).join("\n");

                            const header = (page.controller ? page.controller.appName : qsTr("О программе")) +
                                           (page.controller && page.controller.description ? "\n" + page.controller.description : "");

                            clipboardHelper.copyText(header + "\n\n" + lines);
                        }
                    }

                    Item {
                        Layout.fillWidth: true // Распорка прижимает кнопку "Закрыть" вправо
                    }

                    PanelButton {
                        text: qsTr("Закрыть")
                        accent: Theme.panel
                        textColor: Theme.text
                        Layout.fillWidth: false
                        Layout.preferredWidth: 140
                        Layout.preferredHeight: 36

                        onClicked: {
                            generalStack.replace("../DefaultPage.qml")
                        }
                    }
                }
            }
        }
    }
}