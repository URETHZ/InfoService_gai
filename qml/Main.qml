import QtQuick
import QtQuick.Controls

ApplicationWindow {
    id: mainFrame
    width: 700
    height: 500
    visible: true
    title: "АИС ГАИ"
    color: "#1e1e1e"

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

        // Иконки пунктов меню. Ключ - "модуль:функция", потому что в одной dll
        // несколько функций. Новый пункт: добавить svg и одну строку сюда
        readonly property var iconMapping: ({
            "refer:City":            "images/icons/dict_city.svg",
            "refer:Department":      "images/icons/dict_department.svg",
            "refer:Street":          "images/icons/dict_street.svg",
            "refer:Brand":           "images/icons/dict_brand.svg",
            "refer:Model":           "images/icons/dict_model.svg",
            "refer:LicenseCategory": "images/icons/dict_license.svg"
        })

        // "REFER.dll" и "REFER" считаются одним модулем
        function moduleName(node) {
            return String(node.dll_name || "").toLowerCase().replace(/\.dll$/, "")
        }

        function getIconPath(node) {
            return iconMapping[moduleName(node) + ":" + node.func_name]
                    || "images/icons/menu_default.svg"
        }

        // Функция получения пути
        function getPagePath(menuId) {
            return pageMapping[menuId] || "modules/DefaultPage.qml"
        }
    }
}
