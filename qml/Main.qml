import QtQuick
import QtQuick.Controls

ApplicationWindow {
    id: mainFrame
    width: 700
    height: 500
    visible: true
    title: "АИС ГАИ"
    color: "#1e1e1e"

    // Общий фон всего приложения. Страницы с прозрачным фоном показывают его.
    background: Rectangle {
        color: "#1e1e1e"

        // Плитка не растягивается и привязана к левому верхнему углу,
        // поэтому при ресайзе узор стоит на месте, а лишнее обрезается
        Image {
            anchors.fill: parent
            source: "images/icons/bg_pattern.svg"
            sourceSize: Qt.size(320, 320)
            fillMode: Image.Tile
            horizontalAlignment: Image.AlignLeft
            verticalAlignment: Image.AlignTop
        }
    }

    // Стек экранов
    StackView {
        id: mainStack
        anchors.fill: parent

        // При запуске программы показываем экран логина
        initialItem: "LoginScreen.qml"
    }

    Item {
        id:pageList
        readonly property var pageMapping: ({
            85: "modules/dict/DictionaryPage.qml",          // Справочники
            77: "modules/dict/DictionaryPage.qml",
            82: "modules/dict/DictionaryPage.qml",          // Справочники
            79: "modules/dict/DictionaryPage.qml",
            72: "modules/dict/DictionaryPage.qml",
            73: "DtpPage.qml",                 // ДТП
            75: "MileageReportPage.qml",       // Автомобили с пробегом
            84: "OverdueInspectionPage.qml",   // Просроченный техосмотр
            87: "StolenCarsPage.qml",          // Угнанные автомобили
            88: "RightHandCarsPage.qml",       // Автомобили с правым рулём
            74: "AboutPage.qml",               // О программе
            76: "HelpPage.qml",                // Содержание
            80: "SettingsPage.qml",            // Настройка
            81: "ChangePasswordPage.qml"       // Сменить пароль
        })

        // Функция получения пути
        function getPagePath(menuId) {
            return pageMapping[menuId] || "modules/DefaultPage.qml"
        }
    }
}
