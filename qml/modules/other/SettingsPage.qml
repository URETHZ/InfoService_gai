import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Gai

// Страница «Разное -> Настройки» (MAIN.dll, функция Settings). controller - SettingsBackend.
// Порядок: load(login) -> save(key, value); 2FA: beginTotpSetup -> confirmTotpSetup(code).
Page {
    id: page
    property var controller

    background: null // в зазоре 8px виден узор рабочей области

    property string okText: ""

    readonly property bool canEdit: controller ? controller.canEdit : false
    readonly property bool light: controller ? controller.theme === "light" : false
    readonly property bool setupVisible: controller ? controller.totpSecret !== "" : false
    readonly property bool enabled2fa: controller ? controller.totpEnabled : false

    // Варианты автоблокировки (value - минуты, уходит в настройки; label - только для показа)
    readonly property var lockOptions: [
        { value: 0,   label: qsTr("Выключена") },
        { value: 5,   label: qsTr("%n минут", "", 5) },
        { value: 10,  label: qsTr("%n минут", "", 10) },
        { value: 15,  label: qsTr("%n минут", "", 15) },
        { value: 30,  label: qsTr("%n минут", "", 30) },
        { value: 60,  label: qsTr("%n минут", "", 60) },
        { value: 120, label: qsTr("%n минут", "", 120) }
    ]

    function keyLabel(key) {
        const map = {
            theme: qsTr("Тема"), fontSize: qsTr("Размер шрифта"), language: qsTr("Язык"),
            confirmDelete: qsTr("Подтверждение удаления"), autoLockMin: qsTr("Автоблокировка"),
            exportDir: qsTr("Папка экспорта"), totpEnabled: "2FA"
        };
        return map[key] || key;
    }

    function syncCombos() {
        if (!controller) return;
        fontBox.currentIndex = Math.max(0, Math.min(12, controller.fontSize - 10));
        let li = 0;
        for (let i = 0; i < controller.languages.length; ++i)
            if (controller.languages[i].id === controller.language) li = i;
        langBox.currentIndex = li;
        for (let j = 0; j < lockOptions.length; ++j)
            if (lockOptions[j].value === controller.autoLockMin) lockBox.currentIndex = j;
    }

    Component.onCompleted: {
        if (controller)
            controller.load(Authorization.currentLogin);
    }

    Connections {
        target: page.controller
        function onLoaded() {
            Theme.setMode(page.controller.theme);
            Theme.setFontSize(page.controller.fontSize);
            LanguageManager.apply(page.controller.language);
            page.syncCombos();
            page.okText = qsTr("Настройки загружены");
            okTimer.restart();
        }
        function onSettingSaved(key, value) {
            if (key === "theme") Theme.setMode(value);
            if (key === "fontSize") Theme.setFontSize(value);
            if (key === "language") LanguageManager.apply(value);
            page.okText = qsTr("Сохранено: %1").arg(page.keyLabel(key));
            okTimer.restart();
            if (key === "totpEnabled") { setupCode.text = ""; disableCode.text = ""; }
        }
        function onErrorTextChanged() {
            if (page.controller && page.controller.errorText !== "") {
                page.okText = "";
                page.syncCombos(); // откатываем выбор к значению из БД
            }
        }
    }

    Timer { id: okTimer; interval: 2600; onTriggered: page.okText = "" }

    // Скрытый помощник копирования (как в «О программе»)
    TextArea {
        id: clipboardHelper
        visible: false
        function copyText(t) { text = t; selectAll(); copy(); }
    }

    // ===================== общие компоненты в стиле приложения =====================

    component AppScrollBar: ScrollBar {
        policy: ScrollBar.AsNeeded
        contentItem: Rectangle {
            implicitWidth: 6; implicitHeight: 6; radius: 3
            color: parent.pressed ? Theme.scrollThumbPressed : parent.hovered ? Theme.borderStrong : Theme.scrollThumb
        }
        background: Rectangle { implicitWidth: 8; implicitHeight: 8; radius: 3; color: Theme.scrollTrack }
    }

    component AppComboBox: ComboBox {
        id: box
        property string suffix: ""
        implicitHeight: 34
        focusPolicy: Qt.NoFocus
        hoverEnabled: true

        delegate: ItemDelegate {
            id: del
            required property int index
            width: ListView.view.width
            height: 30
            hoverEnabled: true
            contentItem: Text {
                text: box.textAt(del.index) + box.suffix
                color: del.highlighted ? "#ffffff" : Theme.text
                font.pixelSize: Theme.fs(13)
                verticalAlignment: Text.AlignVCenter
                leftPadding: 8
            }
            background: Rectangle {
                radius: 4
                color: del.highlighted ? Theme.accentSoft : del.hovered ? Theme.hover : "transparent"
            }
        }
        contentItem: Text {
            text: box.currentText + box.suffix
            color: box.enabled ? Theme.text : Theme.textDisabled
            font.pixelSize: Theme.fs(13)
            leftPadding: 12
            rightPadding: 28
            elide: Text.ElideRight
            verticalAlignment: Text.AlignVCenter
        }
        indicator: Text {
            text: "▾"
            color: Theme.textMuted
            font.pixelSize: Theme.fs(12)
            x: box.width - width - 10
            y: (box.height - height) / 2
            rotation: box.popup.visible ? 180 : 0
            Behavior on rotation { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        }
        background: Rectangle {
            radius: 6
            color: box.down ? Theme.hover : Theme.panel
            border.width: 1
            border.color: box.popup.visible || box.hovered ? Theme.accent : Theme.border
        }
        popup: Popup {
            y: box.height + 4
            width: box.width
            padding: 4
            height: Math.min(implicitContentHeight + topPadding + bottomPadding, 260)
            background: Rectangle { color: Theme.card; border.color: Theme.border; radius: 6 }
            contentItem: ListView {
                clip: true
                implicitHeight: contentHeight
                model: box.popup.visible ? box.delegateModel : null
                currentIndex: box.highlightedIndex
                ScrollBar.vertical: AppScrollBar {}
            }
        }
    }

    component AppSwitch: Switch {
        id: sw
        focusPolicy: Qt.NoFocus
        hoverEnabled: true
        contentItem: Item {}
        indicator: Rectangle {
            implicitWidth: 44; implicitHeight: 22
            x: sw.leftPadding
            y: (sw.height - height) / 2
            radius: 11
            color: sw.checked ? Theme.accent : Theme.control
            border.width: 1
            border.color: sw.checked ? Qt.lighter(Theme.accent, 1.25)
                        : sw.hovered ? Theme.borderStrong : Theme.border
            Behavior on color { ColorAnimation { duration: 140 } }
            Rectangle {
                width: 16; height: 16; radius: 8
                y: (parent.height - height) / 2
                x: sw.checked ? parent.width - width - 3 : 3
                color: "#ffffff"
                Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            }
        }
        HoverHandler { cursorShape: Qt.PointingHandCursor }
    }

    component AppField: TextField {
        color: Theme.text
        font.pixelSize: Theme.fs(14)
        padding: 10
        selectionColor: Theme.accent
        selectedTextColor: "#ffffff"
        placeholderTextColor: Theme.textDisabled
        background: Rectangle {
            radius: 6
            color: Theme.inputBg
            border.width: 1
            border.color: parent.activeFocus ? Theme.accent : Theme.border
        }
    }

    component SectionHeader: ColumnLayout {
        property string title: ""
        property string desc: ""
        Layout.fillWidth: true
        spacing: 4
        RowLayout {
            spacing: 8
            Rectangle { width: 3; height: 18; radius: 1.5; color: Theme.accent }
            Text { text: title; color: Theme.text; font.pixelSize: Theme.fs(18); font.bold: true }
        }
        Text {
            text: desc
            visible: desc !== ""
            color: Theme.textMuted; font.pixelSize: Theme.fs(12)
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
    }

    component InfoNote: Rectangle {
        property string note: ""
        property color tone: Theme.accent
        Layout.fillWidth: true
        radius: 6
        color: Theme.card
        border.width: 1
        border.color: Theme.control
        implicitHeight: noteText.implicitHeight + 16
        Rectangle { width: 3; height: parent.height; radius: 1.5; color: tone }
        Text {
            id: noteText
            text: note
            anchors.left: parent.left; anchors.right: parent.right
            anchors.leftMargin: 14; anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            wrapMode: Text.Wrap
            color: Theme.textSoft; font.pixelSize: Theme.fs(12)
        }
    }

    component SettingRow: RowLayout {
        property string title: ""
        property string desc: ""
        property alias control: controlSlot.data
        Layout.fillWidth: true
        spacing: 16
        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0          // <-- разрешаем сжимать: desc начнёт переноситься
            Layout.alignment: Qt.AlignVCenter
            spacing: 3
            Text { text: title; color: Theme.text; font.pixelSize: Theme.fs(14); font.bold: true; elide: Text.ElideRight; Layout.fillWidth: true }
            Text {
                text: desc; visible: desc !== ""
                color: Theme.textMuted; font.pixelSize: Theme.fs(12)
                wrapMode: Text.Wrap
                Layout.fillWidth: true
                Layout.minimumWidth: 0      // <-- то же для самого текста
            }
        }
        Item {
            id: controlSlot
            Layout.alignment: Qt.AlignVCenter
            Layout.minimumWidth: implicitWidth   // контролы не сжимаем
            implicitWidth: childrenRect.width
            implicitHeight: childrenRect.height
        }
    }

    component RowSep: Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 1
        color: Theme.separatorSoft
    }

    // Двухпозиционный переключатель темы: 1 — Тёмная, 2 — Светлая
    component ThemeToggle: Rectangle {
        id: tg
        property bool light: false
        property bool interactive: true
        signal picked(bool light)
        width: 230; height: 34; radius: 8
        color: Theme.inputBg
        border.width: 1
        border.color: tgHover.hovered ? Theme.borderStrong : Theme.border
        opacity: interactive ? 1 : 0.55

        Rectangle {
            y: 2; height: parent.height - 4
            width: parent.width / 2 - 4
            x: tg.light ? parent.width - width - 2 : 2
            radius: 6
            color: Theme.accent
            Behavior on x { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
        }
        Row {
            anchors.fill: parent
            Item {
                width: parent.width / 2; height: parent.height
                Row {
                    anchors.centerIn: parent; spacing: 6
                    Canvas {
                        width: 14; height: 14; antialiasing: true
                        anchors.verticalCenter: parent.verticalCenter
                        property bool active: !tg.light
                        onActiveChanged: requestPaint()
                        onPaint: {
                            const ctx = getContext("2d");
                            ctx.reset();
                            ctx.fillStyle = active ? "#ffffff" : Theme.textMuted;
                            ctx.beginPath(); ctx.arc(7, 7, 6, 0, 2 * Math.PI); ctx.fill();
                            ctx.globalCompositeOperation = "destination-out";
                            ctx.beginPath(); ctx.arc(10.5, 4, 5, 0, 2 * Math.PI); ctx.fill();
                        }
                    }
                    Text {
                        text: qsTr("Тёмная")
                        color: !tg.light ? "#ffffff" : Theme.textMuted
                        font.pixelSize: Theme.fs(13); font.bold: !tg.light
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }
            Item {
                width: parent.width / 2; height: parent.height
                Row {
                    anchors.centerIn: parent; spacing: 6
                    Canvas {
                        width: 16; height: 16; antialiasing: true
                        anchors.verticalCenter: parent.verticalCenter
                        property bool active: tg.light
                        onActiveChanged: requestPaint()
                        onPaint: {
                            const ctx = getContext("2d");
                            ctx.reset();
                            const c = active ? "#ffffff" : Theme.textMuted;
                            ctx.fillStyle = c; ctx.strokeStyle = c; ctx.lineWidth = 1.5;
                            ctx.beginPath(); ctx.arc(8, 8, 3.2, 0, 2 * Math.PI); ctx.fill();
                            for (let i = 0; i < 8; ++i) {
                                const a = i * Math.PI / 4;
                                ctx.beginPath();
                                ctx.moveTo(8 + Math.cos(a) * 5, 8 + Math.sin(a) * 5);
                                ctx.lineTo(8 + Math.cos(a) * 7, 8 + Math.sin(a) * 7);
                                ctx.stroke();
                            }
                        }
                    }
                    Text {
                        text: qsTr("Светлая")
                        color: tg.light ? "#ffffff" : Theme.textMuted
                        font.pixelSize: Theme.fs(13); font.bold: tg.light
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }
        }
        HoverHandler { id: tgHover; cursorShape: tg.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor }
        MouseArea {
            anchors.fill: parent
            enabled: tg.interactive
            onClicked: (mouse) => tg.picked(mouse.x < width / 2)
        }
    }

    // ===================== каркас страницы =====================

    Item {
        anchors.fill: parent
        anchors.margins: 8

        Rectangle {
            id: card
            anchors.fill: parent
            color: Theme.card
            radius: 10
            border.width: 1
            border.color: Theme.border
            clip: true

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 12

                // Шапка
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    ColumnLayout {
                        spacing: 2
                        Text { text: qsTr("Настройки"); color: Theme.text; font.pixelSize: Theme.fs(20); font.bold: true }
                        Text { text: qsTr("Профиль пользователя и параметры приложения"); color: Theme.textMuted; font.pixelSize: Theme.fs(13) }
                    }
                    Item { Layout.fillWidth: true }
                    Rectangle {
                        radius: 4; color: Theme.panel
                        border.width: 1; border.color: Theme.border
                        implicitWidth: userRow.implicitWidth + 16
                        implicitHeight: 26
                        Layout.alignment: Qt.AlignVCenter
                        Row {
                            id: userRow
                            anchors.centerIn: parent; spacing: 6
                            Text { text: qsTr("Пользователь:"); color: Theme.textMuted; font.pixelSize: Theme.fs(12) }
                            Text { text: Authorization.currentLogin; color: Theme.text; font.pixelSize: Theme.fs(12); font.bold: true }
                        }
                    }
                }

                Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.border }

                // Индикатор обращения к БД
                Item {
                    id: busyTrack
                    Layout.fillWidth: true
                    Layout.preferredHeight: 2
                    visible: page.controller ? page.controller.busy : false
                    clip: true
                    Rectangle {
                        width: 120; height: 2; radius: 1; color: Theme.accent
                        NumberAnimation on x {
                            running: busyTrack.visible
                            from: -140; to: busyTrack.width
                            duration: 1000; loops: Animation.Infinite
                        }
                    }
                }

                // Тело: вкладки слева, содержимое справа
                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 12

                    Rectangle {
                        Layout.preferredWidth: Math.min(240, Math.max(170, Math.round(card.width * 0.26)))
                        Layout.fillHeight: true
                        color: Theme.panel
                        radius: 6
                        border.width: 1
                        border.color: Theme.border

                        ScrollView {
                            anchors.fill: parent
                            anchors.margins: 4
                            contentWidth: availableWidth
                            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                            ScrollBar.vertical: AppScrollBar {}

                            ListView {
                                id: sectionList
                                currentIndex: 0
                                clip: true
                                spacing: 2
                                boundsBehavior: Flickable.StopAtBounds
                                model: ListModel {
                                    ListElement { title: QT_TR_NOOP("Безопасность"); desc: QT_TR_NOOP("2FA и защита") }
                                    ListElement { title: QT_TR_NOOP("Внешний вид"); desc: QT_TR_NOOP("Тема и шрифт") }
                                    ListElement { title: QT_TR_NOOP("Основные"); desc: QT_TR_NOOP("Язык и поведение") }
                                }
                                delegate: AbstractButton {
                                    id: tabButton
                                    required property string title
                                    required property string desc
                                    required property int index
                                    readonly property bool isCurrent: sectionList.currentIndex === index
                                    width: sectionList.width
                                    height: tabCol.implicitHeight + 16
                                    padding: 8
                                    leftPadding: 14
                                    hoverEnabled: true
                                    focusPolicy: Qt.NoFocus
                                    onClicked: sectionList.currentIndex = index
                                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                                    background: Rectangle {
                                        radius: 4
                                        color: tabButton.isCurrent ? Theme.selected
                                             : tabButton.hovered ? Theme.hover : "transparent"
                                        Rectangle {
                                            width: 3; height: parent.height; radius: 1.5
                                            color: Theme.accent; visible: tabButton.isCurrent
                                        }
                                    }
                                    contentItem: Column {
                                        id: tabCol
                                        spacing: 2
                                        Text {
                                            text: qsTr(tabButton.title)
                                            color: tabButton.isCurrent ? "#ffffff" : Theme.textSoft
                                            font.pixelSize: Theme.fs(13); font.bold: tabButton.isCurrent
                                            width: tabButton.availableWidth
                                            wrapMode: Text.Wrap
                                        }
                                        Text {
                                            text: qsTr(tabButton.desc)
                                            color: tabButton.isCurrent ? Theme.textMuted : Theme.textDisabled
                                            font.pixelSize: Theme.fs(11)
                                            width: tabButton.availableWidth
                                            wrapMode: Text.Wrap
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        color: Theme.workspace
                        radius: 6
                        border.width: 1
                        border.color: Theme.border

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 14
                            spacing: 10

                            InfoNote {
                                visible: !page.canEdit
                                tone: Theme.warning
                                note: qsTr("Режим чтения: нет права изменения (E) для этого раздела. Значения можно только просматривать.")
                            }

                            StackLayout {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                currentIndex: sectionList.currentIndex

                                // ============ 1. БЕЗОПАСНОСТЬ ============
                                ScrollView {
                                    id: secScroll
                                    contentWidth: availableWidth
                                    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                                    ScrollBar.vertical: AppScrollBar {}
                                    ColumnLayout {
                                        width: secScroll.availableWidth
                                        spacing: 14

                                        SectionHeader {
                                            title: qsTr("Безопасность")
                                            desc: qsTr("Двухфакторная аутентификация через Google Authenticator — для восстановления пароля.")
                                        }

                                        // Статус 2FA
                                        Rectangle {
                                            Layout.fillWidth: true
                                            radius: 6
                                            color: Theme.card
                                            border.width: 1
                                            border.color: page.enabled2fa ? Qt.alpha(Theme.success, 0.4) : Theme.border
                                            implicitHeight: statusRow.implicitHeight + 20
                                            RowLayout {
                                                id: statusRow
                                                anchors.left: parent.left; anchors.right: parent.right
                                                anchors.verticalCenter: parent.verticalCenter
                                                anchors.margins: 12
                                                spacing: 10
                                                Rectangle {
                                                    width: 10; height: 10; radius: 5
                                                    color: page.enabled2fa ? Theme.success : Theme.textDisabled
                                                }
                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 2
                                                    Text { text: qsTr("Двухфакторная аутентификация"); color: Theme.text; font.pixelSize: Theme.fs(14); font.bold: true }
                                                    Text {
                                                        text: page.enabled2fa
                                                              ? qsTr("Включена. Код из приложения потребуется для восстановления пароля.")
                                                              : qsTr("Не настроена. Пароль защищён только Argon2id-хешем.")
                                                        color: Theme.textMuted; font.pixelSize: Theme.fs(12)
                                                        wrapMode: Text.Wrap; Layout.fillWidth: true
                                                    }
                                                }
                                                Text {
                                                    text: page.enabled2fa ? qsTr("ВКЛ") : qsTr("ВЫКЛ")
                                                    color: page.enabled2fa ? Theme.success : Theme.textMuted
                                                    font.pixelSize: Theme.fs(11); font.bold: true
                                                }
                                            }
                                        }

                                        // --- не настроена: приглашение ---
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            visible: !page.enabled2fa && !page.setupVisible
                                            spacing: 10
                                            Text {
                                                Layout.fillWidth: true
                                                wrapMode: Text.Wrap
                                                color: Theme.textSoft; font.pixelSize: Theme.fs(13)
                                                text: qsTr("Приложение на телефоне генерирует одноразовый код каждые 30 секунд. ")
                                                    + qsTr("Ключ хранится в базе в зашифрованном виде и привязывается только после ")
                                                    + qsTr("подтверждения кодом из приложения.")
                                            }
                                            PanelButton {
                                                text: qsTr("Настроить 2FA")
                                                accent: Theme.accent
                                                enabled: page.canEdit
                                                Layout.fillWidth: false
                                                Layout.preferredWidth: 170
                                                Layout.preferredHeight: 34
                                                onClicked: page.controller.beginTotpSetup()
                                            }
                                        }

                                        // --- мастер настройки ---
                                        Rectangle {
                                            Layout.fillWidth: true
                                            visible: page.setupVisible
                                            radius: 6
                                            color: Theme.card
                                            border.width: 1
                                            border.color: Theme.accentSoft
                                            implicitHeight: setupCol.implicitHeight + 24
                                            ColumnLayout {
                                                id: setupCol
                                                anchors.left: parent.left; anchors.right: parent.right
                                                anchors.top: parent.top
                                                anchors.margins: 12
                                                spacing: 12

                                                RowLayout {
                                                    spacing: 8
                                                    Rectangle { width: 20; height: 20; radius: 10; color: Theme.accentSoft; border.color: Theme.accent; border.width: 1
                                                        Text { anchors.centerIn: parent; text: "1"; color: "#ffffff"; font.pixelSize: Theme.fs(11); font.bold: true } }
                                                    Text { text: qsTr("Установите Google Authenticator на телефон"); color: Theme.text; font.pixelSize: Theme.fs(13); font.bold: true }
                                                }
                                                RowLayout {
                                                    spacing: 8
                                                    Rectangle { width: 20; height: 20; radius: 10; color: Theme.accentSoft; border.color: Theme.accent; border.width: 1
                                                        Text { anchors.centerIn: parent; text: "2"; color: "#ffffff"; font.pixelSize: Theme.fs(11); font.bold: true } }
                                                    Text {
                                                        Layout.fillWidth: true; wrapMode: Text.Wrap
                                                        text: qsTr("Выберите «Ввести ключ настройки», тип ключа — «По времени», и введите:")
                                                        color: Theme.textSoft; font.pixelSize: Theme.fs(13)
                                                    }
                                                }
                                                Rectangle {
                                                    Layout.fillWidth: true
                                                    radius: 6; color: Theme.workspace
                                                    border.width: 1; border.color: Theme.border
                                                    implicitHeight: secretText.implicitHeight + 16
                                                    Text {
                                                        id: secretText
                                                        anchors.left: parent.left; anchors.right: parent.right
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        anchors.margins: 10
                                                        text: page.controller
                                                              ? page.controller.totpSecret.replace(/(.{4})/g, "$1 ").trim()
                                                              : ""
                                                        font.family: "Consolas"; font.pixelSize: Theme.fs(16); font.bold: true
                                                        color: Theme.success
                                                        wrapMode: Text.WrapAnywhere
                                                    }
                                                }
                                                RowLayout {
                                                    spacing: 8
                                                    PanelButton {
                                                        text: qsTr("Копировать ключ")
                                                        accent: Theme.panel
                                                        Layout.fillWidth: false
                                                        Layout.preferredWidth: 150; Layout.preferredHeight: 28
                                                        onClicked: clipboardHelper.copyText(page.controller.totpSecret)
                                                    }
                                                    PanelButton {
                                                        text: qsTr("Копировать ссылку")
                                                        accent: Theme.panel
                                                        Layout.fillWidth: false
                                                        Layout.preferredWidth: 160; Layout.preferredHeight: 28
                                                        onClicked: clipboardHelper.copyText(page.controller.totpUri)
                                                    }
                                                }
                                                Text {
                                                    Layout.fillWidth: true
                                                    wrapMode: Text.WrapAnywhere
                                                    color: Theme.textDisabled; font.pixelSize: Theme.fs(11)
                                                    text: page.controller ? page.controller.totpUri : ""
                                                }
                                                RowLayout {
                                                    spacing: 8
                                                    Rectangle { width: 20; height: 20; radius: 10; color: Theme.accentSoft; border.color: Theme.accent; border.width: 1
                                                        Text { anchors.centerIn: parent; text: "3"; color: "#ffffff"; font.pixelSize: Theme.fs(11); font.bold: true } }
                                                    Text { text: qsTr("Введите код из приложения для подтверждения"); color: Theme.text; font.pixelSize: Theme.fs(13); font.bold: true }
                                                }
                                                RowLayout {
                                                    spacing: 10
                                                    AppField {
                                                        id: setupCode
                                                        Layout.preferredWidth: 150
                                                        horizontalAlignment: TextInput.AlignHCenter
                                                        font.pixelSize: Theme.fs(18); font.letterSpacing: 3
                                                        maximumLength: 6
                                                        placeholderText: "000000"
                                                        inputMethodHints: Qt.ImhDigitsOnly
                                                        validator: RegularExpressionValidator { regularExpression: /[0-9]{0,6}/ }
                                                    }
                                                    PanelButton {
                                                        text: qsTr("Подтвердить")
                                                        accent: Theme.accent
                                                        enabled: page.canEdit && setupCode.text.length === 6
                                                                 && !(page.controller && page.controller.busy)
                                                        Layout.fillWidth: false
                                                        Layout.preferredWidth: 140; Layout.preferredHeight: 34
                                                        onClicked: page.controller.confirmTotpSetup(setupCode.text)
                                                    }
                                                    PanelButton {
                                                        text: qsTr("Отмена")
                                                        accent: Theme.panel
                                                        Layout.fillWidth: false
                                                        Layout.preferredWidth: 100; Layout.preferredHeight: 34
                                                        onClicked: { setupCode.text = ""; page.controller.cancelTotpSetup(); }
                                                    }
                                                }
                                            }
                                        }

                                        // --- включена: отключение ---
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            visible: page.enabled2fa && !page.setupVisible
                                            spacing: 10
                                            Text {
                                                Layout.fillWidth: true; wrapMode: Text.Wrap
                                                color: Theme.textSoft; font.pixelSize: Theme.fs(13)
                                                text: qsTr("Для отключения 2FA введите текущий код из приложения. ")
                                                    + qsTr("Повторная настройка создаст новый ключ и заменит прежний.")
                                            }
                                            RowLayout {
                                                spacing: 10
                                                AppField {
                                                    id: disableCode
                                                    Layout.preferredWidth: 150
                                                    horizontalAlignment: TextInput.AlignHCenter
                                                    font.pixelSize: Theme.fs(18); font.letterSpacing: 3
                                                    maximumLength: 6
                                                    placeholderText: "000000"
                                                    inputMethodHints: Qt.ImhDigitsOnly
                                                    validator: RegularExpressionValidator { regularExpression: /[0-9]{0,6}/ }
                                                }
                                                PanelButton {
                                                    text: qsTr("Отключить 2FA")
                                                    accent: Theme.dangerButton
                                                    enabled: page.canEdit && disableCode.text.length === 6
                                                             && !(page.controller && page.controller.busy)
                                                    Layout.fillWidth: false
                                                    Layout.preferredWidth: 150; Layout.preferredHeight: 34
                                                    onClicked: page.controller.disableTotp(disableCode.text)
                                                }
                                            }
                                        }

                                        InfoNote {
                                            tone: Theme.accent
                                            note: qsTr("Пароль хранится как Argon2id-хеш с индивидуальной солью. ")
                                                + qsTr("Ключ 2FA шифруется перед записью в БД и не сохраняется на диске.")
                                        }
                                        Item { Layout.preferredHeight: 4 }
                                    }
                                }

                                // ============ 2. ВНЕШНИЙ ВИД ============
                                ScrollView {
                                    id: lookScroll
                                    contentWidth: availableWidth
                                    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                                    ScrollBar.vertical: AppScrollBar {}
                                    ColumnLayout {
                                        width: lookScroll.availableWidth
                                        spacing: 14

                                        SectionHeader {
                                            title: qsTr("Внешний вид")
                                            desc: qsTr("Тема оформления и размер шрифта интерфейса.")
                                        }

                                        SettingRow {
                                            title: qsTr("Тема оформления")
                                            desc: qsTr("Положение 1 — тёмная, положение 2 — светлая.")
                                            control: ThemeToggle {
                                                light: page.light
                                                interactive: page.canEdit
                                                onPicked: function(l) {
                                                    page.controller.save("theme", l ? "light" : "dark");
                                                }
                                            }
                                        }

                                        // Живое мини-превью темы
                                        Rectangle {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 58
                                            radius: 6
                                            clip: true
                                            color: page.light ? "#f3f3f3" : Theme.workspace
                                            border.width: 1; border.color: Theme.border
                                            Behavior on color { ColorAnimation { duration: 220 } }
                                            Rectangle {
                                                width: 16; height: parent.height
                                                color: page.light ? "#e4e4e4" : Theme.panelAlt
                                                Behavior on color { ColorAnimation { duration: 220 } }
                                                Rectangle { x: 5; y: 10; width: 6; height: 6; radius: 3; color: Theme.accent }
                                                Rectangle { x: 5; y: 22; width: 6; height: 6; radius: 3; color: page.light ? "#c0c0c0" : Theme.border }
                                                Rectangle { x: 5; y: 34; width: 6; height: 6; radius: 3; color: page.light ? "#c0c0c0" : Theme.border }
                                            }
                                            Rectangle {
                                                x: 16; width: parent.width - 16; height: 8
                                                color: page.light ? "#dddddd" : Theme.topBar
                                                Behavior on color { ColorAnimation { duration: 220 } }
                                            }
                                            Column {
                                                x: 28; y: 16; spacing: 6
                                                Rectangle { width: 130; height: 6; radius: 3; color: Theme.accent }
                                                Rectangle { width: 96; height: 6; radius: 3
                                                    color: page.light ? "#c8c8c8" : "#3f3f46"
                                                    Behavior on color { ColorAnimation { duration: 220 } } }
                                                Rectangle { width: 112; height: 6; radius: 3
                                                    color: page.light ? "#c8c8c8" : "#3f3f46"
                                                    Behavior on color { ColorAnimation { duration: 220 } } }
                                            }
                                            Text {
                                                anchors.right: parent.right; anchors.rightMargin: 12
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: qsTr("Аа Bb 123")
                                                font.pixelSize: Theme.fs(14)
                                                color: page.light ? "#1e1e1e" : Theme.text
                                                Behavior on color { ColorAnimation { duration: 220 } }
                                            }
                                        }

                                        RowSep {}

                                        SettingRow {
                                            title: qsTr("Размер шрифта")
                                            desc: qsTr("Базовый размер текста таблиц и панелей, от 10 до 22 px.")
                                            control: AppComboBox {
                                                id: fontBox
                                                width: 150
                                                suffix: " px"
                                                enabled: page.canEdit
                                                model: [10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22]
                                                currentIndex: 4
                                                onActivated: page.controller.save("fontSize", currentValue)
                                            }
                                        }
                                        Rectangle {
                                            Layout.fillWidth: true
                                            radius: 6; color: Theme.card
                                            border.width: 1; border.color: Theme.control
                                            implicitHeight: previewText.implicitHeight + 20
                                            Text {
                                                id: previewText
                                                anchors.left: parent.left; anchors.right: parent.right
                                                anchors.verticalCenter: parent.verticalCenter
                                                anchors.margins: 12
                                                wrapMode: Text.Wrap
                                                text: qsTr("Съешь же ещё этих мягких французских булок, да выпей чаю. 0123456789")
                                                color: Theme.text
                                                font.pixelSize: fontBox.currentValue > 0 ? fontBox.currentValue : 14
                                            }
                                        }

                                        InfoNote {
                                            tone: Theme.accent
                                            note: qsTr("Выбор сохраняется в профиль (БД и settings.ini). ")
                                        }
                                        Item { Layout.preferredHeight: 4 }
                                    }
                                }

                                // ============ 3. ОСНОВНЫЕ ============
                                ScrollView {
                                    id: genScroll
                                    contentWidth: availableWidth
                                    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                                    ScrollBar.vertical: AppScrollBar {}
                                    ColumnLayout {
                                        width: genScroll.availableWidth
                                        spacing: 14

                                        SectionHeader {
                                            title: qsTr("Основные")
                                            desc: qsTr("Язык и поведение приложения при работе с записями.")
                                        }

                                        SettingRow {
                                            title: qsTr("Язык интерфейса")
                                            desc: qsTr("Язык меню и сообщений. Применяется сразу.")
                                            control: AppComboBox {
                                                id: langBox
                                                width: 180
                                                enabled: page.canEdit
                                                textRole: "title"
                                                model: page.controller ? page.controller.languages : []
                                                onActivated: function(i) { page.controller.save("language", page.controller.languages[i].id) }
                                            }
                                        }
                                        RowSep {}
                                        SettingRow {
                                            title: qsTr("Подтверждать удаление")
                                            desc: qsTr("Показывать диалог подтверждения перед удалением записи.")
                                            control: AppSwitch {
                                                id: confirmSwitch
                                                enabled: page.canEdit
                                                checked: page.controller ? page.controller.confirmDelete : true
                                                onToggled: page.controller.save("confirmDelete", checked)
                                            }
                                        }
                                        RowSep {}
                                        SettingRow {
                                            title: qsTr("Автоблокировка")
                                            desc: qsTr("Завершать сеанс при бездействии. «Выключена» — сеанс не ограничивается.")
                                            control: AppComboBox {
                                                id: lockBox
                                                width: 180
                                                enabled: page.canEdit
                                                textRole: "label"
                                                model: page.lockOptions
                                                onActivated: page.controller.save("autoLockMin", page.lockOptions[index].value)
                                            }
                                        }
                                        RowSep {}
                                        SettingRow {
                                            title: qsTr("Папка экспорта")
                                            desc: qsTr("Куда сохранять отчёты Word и Excel. Пусто — папка «Документы».")
                                            control: Row {
                                                spacing: 8
                                                AppField {
                                                    id: exportField
                                                    width: 220
                                                    enabled: page.canEdit
                                                    placeholderText: "C:\\Users\\...\\Documents"
                                                    onEditingFinished: {
                                                        if (page.controller && text !== page.controller.exportDir)
                                                            page.controller.save("exportDir", text);
                                                    }
                                                }
                                                PanelButton {
                                                    text: qsTr("Сбросить")
                                                    accent: Theme.panel
                                                    enabled: page.canEdit
                                                    width: 96; height: 34
                                                    onClicked: page.controller.save("exportDir", "")
                                                }
                                            }
                                        }
                                        Binding {
                                            target: exportField
                                            property: "text"
                                            value: page.controller ? page.controller.exportDir : ""
                                            when: !exportField.activeFocus
                                        }

                                        InfoNote {
                                            tone: Theme.accent
                                            note: qsTr("Все значения записываются в systemval.user_settings и в settings.ini ")
                                                + qsTr("рядом с настройками подключения — они доступны и без соединения с БД.")
                                        }
                                        Item { Layout.preferredHeight: 4 }
                                    }
                                }
                            }
                        }
                    }
                }

                // Нижняя панель: поле ответа + «Закрыть»
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Text {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        elide: Text.ElideRight
                        font.pixelSize: Theme.fs(13)
                        readonly property string err: page.controller ? page.controller.errorText : ""
                        text: err !== "" ? "● " + err
                            : page.okText !== "" ? "✓ " + page.okText
                            : (page.controller && page.controller.busy) ? qsTr("Сохранение…") : qsTr("Готово")
                        color: err !== "" ? Theme.danger
                            : page.okText !== "" ? Theme.success : Theme.textMuted
                    }

                    PanelButton {
                        text: qsTr("Закрыть")
                        accent: Theme.panel
                        Layout.fillWidth: false
                        Layout.preferredWidth: 140
                        Layout.preferredHeight: 36
                        onClicked: generalStack.replace("../DefaultPage.qml")
                    }
                }
            }
        }
    }
}