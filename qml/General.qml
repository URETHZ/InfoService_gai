import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Gai

Page {
    id: generalFrame

    property var sideItems: []     // кнопки левой панели: { node, icon }
    property int activeMenuId: -1  // открытый сейчас пункт
    property bool working: true

    Component.onCompleted: {
        mainFrame.title = qsTr("АИС ГАИ - Главное меню")
        mainFrame.minimumWidth = 500
        mainFrame.minimumHeight = 500
        buildMenu()
    }

    // Все доступные пользователю пункты меню по ключу.
    // Без права на родителя дочерние пункты тоже недоступны, как в верхнем меню
    function indexNodes(nodes, result) {
        for (const node of nodes) {
            if (!Authorization.haveRightsToModule(node.menu_id, 1))
                continue
            result[pageList.nodeKey(node)] = node
            indexNodes(node.childrens || [], result)
        }
        return result
    }

    // Кнопки левой панели в порядке из pageList.sideBarItems
    function collectSideItems() {
        const available = indexNodes(Authorization.menuTree, {})
        const result = []
        for (const entry of pageList.sideBarItems) {
            const node = available[entry.key]
            if (node)
                result.push({ node: node, icon: entry.icon })
        }
        return result
    }

    // Есть ли пункт с таким menu_id внутри ветки
    function containsMenuId(node, menuId) {
        return (node.childrens || []).some(
                    child => child.menu_id === menuId || containsMenuId(child, menuId))
    }

    property int connId: 0

    Timer {
        interval: 3000
        repeat: true
        onTriggered: connId = Authorization.initConnectionAsync()
        running: generalFrame.visible
    }

    function buildMenu() {
        sideItems = collectSideItems()

        const comp = Qt.createComponent("MenuNode.qml")
        if (comp.status !== Component.Ready) {
            console.error(comp.errorString())
            return
        }
        for (const node of Authorization.menuTree) {
            if(Authorization.haveRightsToModule(node.menu_id, 1)) {
                const menu = comp.createObject(menuBar, { nodeData: node })
                menu.itemTriggered.connect(generalFrame.openModule)
                menuBar.addMenu(menu)
            }
        }
    }

    // Сюда придёт клик по любому листу меню
    function openModule(node) {
        if(LibsLoader.loadModule(node.dll_name)){
            var lib = LibsLoader.runModuleFunction(node.dll_name, node.func_name, node.menu_id);
            if(lib)
            {
                const comp = Qt.createComponent(pageList.getNodePagePath(node))
                if (comp.status !== Component.Ready) {
                    console.error(comp.errorString())
                    return
                }
                const obj = comp.createObject(generalStack, {controller: lib})
                generalStack.replace(obj)
                activeMenuId = node.menu_id
                errorText.text = ""
            }
            else{
                errorText.text = LibsLoader.error ? qsTr("● Ошибка: %1").arg(LibsLoader.error) : qsTr("Незвестная ошибка")
            }
        }
        else {
            errorText.text = LibsLoader.error ? qsTr("● Ошибка: %1").arg(LibsLoader.error) : qsTr("Незвестная ошибка")
        }
    }

    Connections {
        target: Authorization
        function onConnectionSuccess() {
            dbConnection.isOnline = true
        }

        function onConnectionFailed(error) {
            dbConnection.isOnline = false
        }
    }

    // Верхняя панель
    Rectangle {
        id: topBar
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 30
        color: Theme.topBar
        z: 10

        // Меню слева
        MenuBar {
            id: menuBar
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            padding: 0
            spacing: 0
            background: Rectangle { color: "transparent" }

            delegate: MenuBarItem {
                id: barItem
                padding: 0
                horizontalPadding: 10
                implicitHeight: 30

                contentItem: Text {
                    text: barItem.text
                    color: Theme.text
                    font.pixelSize: Theme.fs(15)
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                background: Rectangle {
                    color: barItem.highlighted ? Theme.accentHover : "transparent"
                }
            }
        }

        // Кнопка пользователя справа
        Item {
            id: userBtn
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: userRow.implicitWidth + 24

            Rectangle {
                anchors.fill: parent
                color: (userHover.hovered || userMenu.opened) ? Theme.accentHover : "transparent"
            }

            Row {
                id: userRow
                anchors.centerIn: parent
                spacing: 6

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Authorization.currentLogin !== "" ? Authorization.currentLogin : qsTr("Пользователь")
                    color: Theme.text
                    font.pixelSize: Theme.fs(15)
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: userMenu.opened ? "▾" : "▸"
                    color: Theme.text
                    font.pixelSize: Theme.fs(12)
                }
            }

            HoverHandler { id: userHover; cursorShape: Qt.PointingHandCursor }
            TapHandler {
                onTapped: {
                    userMenu.opened ? userMenu.close() : userMenu.open()
                }
            }

            // Меню действий сессии (parent = userBtn, поэтому x и y считаются от кнопки)
            Menu {
                id: userMenu
                y: userBtn.height
                x: userBtn.width - width
                width: 200
                closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent

                background: Rectangle {
                    color: Theme.topBar
                    border.color: Theme.border
                    radius: 6
                }

                StyledMenuItem {
                    text: qsTr("Сменить пользователя")
                    onTriggered: {
                        Authorization.logout()
                        mainStack.replace("LoginScreen.qml")
                    }
                }
                MenuSeparator {
                    contentItem: Rectangle {
                        implicitHeight: 1
                        color: Theme.border
                    }
                }
                StyledMenuItem {
                    text: qsTr("Выход")
                    onTriggered: Qt.quit()
                }
            }
        }
    }

    // Рабочая область: общий узорный фон для всех страниц модулей
    Rectangle {
        anchors.top: topBar.bottom
        anchors.right: parent.right
        anchors.left: scroll.right
        anchors.bottom: statusBar.top
        color: Theme.workspace
        clip: true

        // Плитка не растягивается и привязана к левому верхнему углу,
        // поэтому при ресайзе узор стоит на месте, а лишнее обрезается
        Image {
            opacity: Theme.isDark ? 1 : 0.3
            anchors.fill: parent
            source: "images/icons/bg_pattern.svg"
            sourceSize: Qt.size(320, 320)
            fillMode: Image.Tile
            horizontalAlignment: Image.AlignLeft
            verticalAlignment: Image.AlignTop
        }

        StackView {
            id: generalStack
            anchors.fill: parent
            initialItem: "modules/DefaultPage.qml"

            // Страницы прозрачные, поэтому вместо сдвига - быстрое проявление,
            // чтобы старая и новая не наезжали друг на друга
            replaceEnter: Transition {
                SequentialAnimation {
                    PropertyAction { property: "opacity"; value: 0 }
                    PauseAnimation { duration: 80 }
                    NumberAnimation { property: "opacity"; to: 1; duration: 120 }
                }
            }
            replaceExit: Transition {
                NumberAnimation { property: "opacity"; from: 1; to: 0; duration: 80 }
            }
        }
    }


    // Левая панель быстрого доступа (как Activity Bar в VSCode)
    ScrollView {
        id: scroll
        width: 50
        anchors.top: topBar.bottom
        anchors.left: parent.left
        anchors.bottom: statusBar.top
        background: Rectangle {
            color: Theme.rail
        }
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        ScrollBar.vertical.policy: ScrollBar.AsNeeded

        contentWidth: availableWidth
        contentHeight: leftMenuBar.height

        Column {
            id: leftMenuBar
            width: scroll.availableWidth

            Repeater {
                model: generalFrame.sideItems

                delegate: AbstractButton {
                    id: sideButton
                    required property var modelData
                    readonly property var node: modelData.node
                    readonly property bool isRoot: pageList.isRootNode(node)
                    property var flyout: null // всплывающее меню корневого пункта
                    readonly property bool menuOpened: flyout !== null && flyout.visible
                    readonly property bool active: isRoot
                        ? menuOpened || generalFrame.containsMenuId(node, generalFrame.activeMenuId)
                        : generalFrame.activeMenuId === node.menu_id

                    width: leftMenuBar.width
                    height: 48
                    hoverEnabled: true
                    focusPolicy: Qt.NoFocus

                    // Открывает и закрывает рекурсивное меню справа от кнопки
                    function toggleMenu() {
                        if (!flyout) {
                            const comp = Qt.createComponent("MenuNode.qml")
                            if (comp.status !== Component.Ready) {
                                console.error(comp.errorString())
                                return
                            }
                            flyout = comp.createObject(sideButton, {
                                nodeData: node,
                                // повторное нажатие на кнопку не должно открывать меню заново
                                closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
                            })
                            flyout.itemTriggered.connect(generalFrame.openModule)
                        }
                        if (flyout.visible)
                            flyout.close()
                        else
                            flyout.popup(sideButton, sideButton.width, 0)
                    }

                    // Корневой пункт показывает меню, остальные - тот же обработчик,
                    // что и у пунктов верхнего меню
                    onClicked: {
                        if (isRoot)
                            toggleMenu()
                        else
                            generalFrame.openModule(node)
                    }

                    HoverHandler { cursorShape: Qt.PointingHandCursor }

                    contentItem: Item {
                        Image {
                            anchors.centerIn: parent
                            width: 26
                            height: 26
                            sourceSize: Qt.size(26, 26)
                            source: sideButton.modelData.icon
                            opacity: sideButton.active || sideButton.hovered ? 1 : 0.5
                        }
                    }

                    background: Rectangle {
                        color: sideButton.down ? Theme.railDown : "transparent"

                        // полоска активного пункта
                        Rectangle {
                            width: 2
                            height: parent.height
                            color: Theme.accent
                            visible: sideButton.active
                        }
                    }

                    ToolTip {
                        x: sideButton.width + 4
                        y: (sideButton.height - height) / 2
                        visible: sideButton.hovered && !sideButton.menuOpened
                        delay: 400
                        padding: 8
                        text: sideButton.node.name

                        contentItem: Text {
                            text: sideButton.node.name
                            textFormat: Text.PlainText
                            color: Theme.railText
                            font.pixelSize: Theme.fs(13)
                        }
                        background: Rectangle {
                            color: Theme.rail
                            border.color: Theme.railDown
                            radius: 4
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        id: statusBar
        height: 30
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        color: Theme.statusBar

        Rectangle {
            id: separator
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 2
            color: Theme.separatorSoft
        }

        RowLayout {
            id: connStatusBox
            anchors.top: separator.bottom
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            spacing: 5

            Text {
                id: dbConnectionText
                Layout.alignment: Qt.AlignVCenter
                Layout.leftMargin: 5
                font.pixelSize: Theme.fs(14)
                color: Theme.textMuted
                text: qsTr("Соединение:")
            }
            Text {
                id: dbConnection
                property bool isOnline: true

                Layout.alignment: Qt.AlignVCenter
                Layout.rightMargin: 5

                font.pixelSize: Theme.fs(16)
                color: isOnline ? Theme.success : Theme.danger
                text: "●"
            }
        }

        Rectangle {
            id: verticalSep1
            anchors.top: separator.bottom
            anchors.left: connStatusBox.right
            anchors.bottom: parent.bottom
            width: 2
            color: Theme.separatorSoft
        }

        Text {
            id: errorText
            anchors.top: separator.bottom
            anchors.left: verticalSep1.right
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 5
            verticalAlignment: Text.AlignVCenter

            font.pixelSize: Theme.fs(14)
            color: Theme.danger
            elide: Text.ElideRight
        }
    }
}