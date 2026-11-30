import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Gai // Для доступа к синглтону Authorization

Page {
    id: defPage
    background: Rectangle { color: "#1e1e24" } // Темный фон

    // Функция для определения времени суток
    function getGreeting() {
        let hour = new Date().getHours();
        if (hour >= 5 && hour < 12) return "Доброе утро";
        if (hour >= 12 && hour < 18) return "Добрый день";
        return "Добрый вечер";
    }

    // ГЛАВНЫЙ КОНТЕЙНЕР
    ColumnLayout {
        anchors.centerIn: parent
        width: Math.min(parent.width * 0.7, 450) // Ограничиваем максимальную ширину
        spacing: 30 // Отступ между приветствием и подсказками

        // --- БЛОК ПРИВЕТСТВИЯ ---
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 15
            Layout.alignment: Qt.AlignHCenter

            // Логотип. Жестко задаем размеры через Layout, чтобы он не съедал экран
            Image {
                id: defIcon
                source: "../images/icons/logo_gray.svg"
                fillMode: Image.PreserveAspectFit;
                property int size: Math.min(defPage.width, defPage.height) *0.25
                Layout.preferredWidth: size
                Layout.preferredHeight: size
                Layout.alignment: Qt.AlignHCenter
            }

            Text {
                text: getGreeting() + ", " + (Authorization.currentLogin || "Пользователь") + "!"
                color: "white"
                font.pixelSize: 22 // Уменьшенный размер
                font.bold: true
                Layout.alignment: Qt.AlignHCenter
            }
        }

        // --- БЛОК ПОДСКАЗОК ---
        ColumnLayout {
            width: 200
            spacing: 12
            Layout.alignment: Qt.AlignHCenter

            Text {
                text: "Подсказки для начала работы"
                color: "#888888" // Серый цвет
                font.pixelSize: 14
                Layout.alignment: Qt.AlignHCenter
                Layout.bottomMargin: 10
            }

            // Подсказка 1
            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: "Выберите модуль"
                    color: "#e0e0e0" // Светло-серый (почти белый)
                    font.pixelSize: 15
                    Layout.fillWidth: true // Занимает всё свободное место, прижимая плашку вправо
                }
                Rectangle {
                    color: "#2c2d30"
                    border.color: "#4d4e4f"
                    border.width: 1
                    radius: 5
                    implicitWidth: tipText1.implicitWidth + 16
                    implicitHeight: tipText1.implicitHeight + 8
                    Text {
                        id: tipText1
                        anchors.centerIn: parent
                        text: "Верхнее меню"
                        color: "#aaaaaa"
                        font.pixelSize: 12
                        font.family: "Consolas"
                    }
                }
            }

            // Подсказка 2
            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: "Поиск по базе"
                    color: "#e0e0e0"
                    font.pixelSize: 15
                    Layout.fillWidth: true
                }
                Rectangle {
                    color: "#2c2d30"
                    border.color: "#4d4e4f"
                    border.width: 1
                    radius: 5
                    implicitWidth: tipText2.implicitWidth + 16
                    implicitHeight: tipText2.implicitHeight + 8
                    Text {
                        id: tipText2
                        anchors.centerIn: parent
                        text: "Ctrl + F"
                        color: "#aaaaaa"
                        font.pixelSize: 12
                        font.family: "Consolas"
                    }
                }
            }

            // Подсказка 3
            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: "Обновить данные"
                    color: "#e0e0e0"
                    font.pixelSize: 15
                    Layout.fillWidth: true
                }
                Rectangle {
                    color: "#2c2d30"
                    border.color: "#4d4e4f"
                    border.width: 1
                    radius: 5
                    implicitWidth: tipText3.implicitWidth + 16
                    implicitHeight: tipText3.implicitHeight + 8
                    Text {
                        id: tipText3
                        anchors.centerIn: parent
                        text: "F5"
                        color: "#aaaaaa"
                        font.pixelSize: 12
                        font.family: "Consolas"
                    }
                }
            }

            // Подсказка 4
            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: "Справка"
                    color: "#e0e0e0"
                    font.pixelSize: 15
                    Layout.fillWidth: true
                }
                Rectangle {
                    color: "#2c2d30"
                    border.color: "#4d4e4f"
                    border.width: 1
                    radius: 5
                    implicitWidth: tipText4.implicitWidth + 16
                    implicitHeight: tipText4.implicitHeight + 8
                    Text {
                        id: tipText4
                        anchors.centerIn: parent
                        text: "F1"
                        color: "#aaaaaa"
                        font.pixelSize: 12
                        font.family: "Consolas"
                    }
                }
            }
        }
    }
}