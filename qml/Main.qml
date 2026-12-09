import QtQuick
import QtQuick.Controls

ApplicationWindow {
    id: mainFrame
    width: 700
    height: 500
    visible: true
    title: qsTr("АИС ГАИ")
    color: Theme.workspace
    font.pixelSize: Theme.fs(14)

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
            82: "modules/dict/DictionaryPage.qml",
            79: "modules/dict/DictionaryPage.qml",
            72: "modules/dict/DictionaryPage.qml",
            85: "modules/dict/DictionaryPage.qml",
            86: "modules/dict/DictionaryPage.qml",
            73: "modules/documents/ReportPage.qml", // ДТП
            75: "modules/documents/ReportPage.qml", // Автомобили с пробегом
            84: "modules/documents/ReportPage.qml", // Просроченный техосмотр
            87: "modules/documents/ReportPage.qml", // Угнанные автомобили
            88: "modules/documents/ReportPage.qml", // Автомобили с правым рулём
            74: "modules/about/AboutPage.qml",               // О программе
            76: "modules/about/HelpPage.qml",                // Содержание
            80: "modules/other/SettingsPage.qml",            // Настройка
            81: "modules/other/ChangePasswordPage.qml", // Сменить пароль
            83: "modules/owners/Owners.qml",
            78: "modules/owners/Owners.qml",
            100: "modules/owners/TheftsPage.qml",       // Угоны
            101: "modules/owners/InspectionsPage.qml",  // Техосмотры
        })

        // Обязательные кнопки левой панели, сверху вниз. Ключ листа - "модуль:функция"
        // (в одной dll несколько функций), ключ корневого пункта - "root:menu_id"
        readonly property var sideBarItems: [
            { key: "root:50",                icon: "images/icons/nav_dictionaries.svg" }, // Справочники
            { key: "docs:AccidentsReport",   icon: "images/icons/doc_accidents.svg" },    // ДТП
            { key: "docs:OverdueInspection", icon: "images/icons/doc_overdue.svg" },      // Просроченный ТО
            { key: "owners:Company",         icon: "images/icons/owner_company.svg" },    // Юрлица
            { key: "owners:Person",          icon: "images/icons/owner_person.svg" },     // Физлица
            { key: "refer:Inspector",        icon: "images/icons/staff_inspector.svg" },  // Инспекторы
            { key: "docs:StolenCars",        icon: "images/icons/doc_stolen.svg" },       // Угнанные авто
            { key: "main:Settings",          icon: "images/icons/main_settings.svg" }     // Настройки
        ]

        // "REFER.dll" и "REFER" считаются одним модулем
        function moduleName(node) {
            return String(node.dll_name || "").toLowerCase().replace(/\.dll$/, "")
        }

        function isRootNode(node) {
            return Number(node.parent_id) === 0
        }

        function nodeKey(node) {
            return isRootNode(node) ? "root:" + node.menu_id
                                    : moduleName(node) + ":" + node.func_name
        }

        // Страницы, которые определяются не по menu_id, а по функции модуля
        // (пункт «Автомобили» можно переносить по меню - его menu_id от этого не зависит)
        readonly property var funcPageMapping: ({
            "Cars": "modules/owners/CarsPage.qml",
            "Accidents": "modules/owners/AccidentsPage.qml"   // раздел «ДТП» (корневой пункт меню)
        })

        // Функция получения пути
        function getPagePath(menuId) {
            return pageMapping[menuId] || "modules/DefaultPage.qml"
        }

        // Путь страницы для пункта меню: сначала по func_name, затем по menu_id
        function getNodePagePath(node) {
            return funcPageMapping[node.func_name] || getPagePath(node.menu_id)
        }
    }
}
