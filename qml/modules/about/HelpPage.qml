import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Gai

// Страница «Справка -> Содержание» (HELP.dll, функция HelpContents). controller - ContentBackend
Page {
    id: page
    property var controller

    background: null // прозрачно: в зазоре 8px виден узор рабочей области

    readonly property var chapters: controller ? controller.chapters : []

    // Обертка для отступа от краев generalStack (8px)
    Item {
        anchors.fill: parent
        anchors.margins: Theme.pageMargin

        // Непрозрачная серая карточка со скругленными углами
        Rectangle {
            id: card
            anchors.fill: parent
            color: Theme.card
            radius: Theme.radiusCard
            border.width: 1
            border.color: Theme.border
            clip: true // содержимое не вылезает за скругления

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 12

                // Заголовок страницы
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: qsTr("Содержание")
                        color: Theme.text
                        font.pixelSize: Theme.fs(20)
                        font.bold: true
                    }
                    Text {
                        text: qsTr("Справка по работе с АИС ГАИ")
                        color: Theme.textMuted
                        font.pixelSize: Theme.fs(13)
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: Theme.border
                }

                // Тело: слева вкладки глав, справа текст выбранной главы
                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 12

                    // Левая колонка - вкладки по содержанию
                    Rectangle {
                        Layout.preferredWidth: Math.min(260, Math.max(180, Math.round(card.width * 0.3)))
                        Layout.fillHeight: true
                        color: Theme.panel
                        radius: Theme.radiusControl
                        border.width: 1
                        border.color: Theme.border

                        ScrollView {
                            anchors.fill: parent
                            anchors.margins: 4
                            contentWidth: availableWidth
                            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

                            ListView {
                                id: chapterList
                                model: page.chapters
                                currentIndex: 0
                                clip: true
                                spacing: 2
                                boundsBehavior: Flickable.StopAtBounds

                                // При смене главы прокручиваем текст к началу
                                onCurrentIndexChanged: {
                                    if (chapterScroll.contentItem)
                                        chapterScroll.contentItem.contentY = 0
                                }

                                delegate: AbstractButton {
                                    id: tabButton
                                    required property var modelData
                                    required property int index
                                    readonly property bool isCurrent: chapterList.currentIndex === index

                                    width: chapterList.width
                                    height: tabLabel.implicitHeight + 16
                                    padding: 8
                                    leftPadding: 14
                                    hoverEnabled: true
                                    focusPolicy: Qt.NoFocus

                                    onClicked: chapterList.currentIndex = index

                                    HoverHandler { cursorShape: Qt.PointingHandCursor }

                                    background: Rectangle {
                                        radius: 4
                                        color: tabButton.isCurrent ? Theme.selected
                                             : tabButton.hovered ? Theme.hover
                                             : "transparent"

                                        // Полоска активной вкладки, как на левой панели General
                                        Rectangle {
                                            width: 3
                                            height: parent.height
                                            radius: 1.5
                                            color: Theme.accent
                                            visible: tabButton.isCurrent
                                        }
                                    }

                                    contentItem: Text {
                                        id: tabLabel
                                        text: tabButton.modelData.title
                                        color: tabButton.isCurrent ? "#ffffff" : Theme.textMuted
                                        font.pixelSize: Theme.fs(13)
                                        wrapMode: Text.Wrap
                                        verticalAlignment: Text.AlignVCenter
                                    }
                                }
                            }
                        }
                    }

                    // Правая колонка - текст главы (Qt RichText из ContentBackend)
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        color: Theme.workspace
                        radius: Theme.radiusControl
                        border.width: 1
                        border.color: Theme.border

                        ScrollView {
                            id: chapterScroll
                            anchors.fill: parent
                            anchors.margins: 4
                            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

                            TextArea {
                                id: chapterView
                                readOnly: true
                                selectByMouse: true
                                textFormat: TextEdit.RichText
                                wrapMode: TextEdit.Wrap
                                text: page.controller
                                      ? page.controller.chapterText(chapterList.currentIndex)
                                      : ""
                                color: Theme.text
                                font.pixelSize: Theme.fs(14)
                                padding: 16
                                background: null
                                selectionColor: Theme.accent
                                selectedTextColor: "#ffffff"
                            }
                        }
                    }
                }

                // Нижняя панель: счетчик глав + кнопка «Закрыть»
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Text {
                        text: chapterList.count > 0
                              ? qsTr("Глава %1 из %2").arg(chapterList.currentIndex + 1).arg(chapterList.count)
                              : ""
                        color: Theme.textMuted
                        font.pixelSize: Theme.fs(13)
                        Layout.alignment: Qt.AlignVCenter
                    }

                    Item { Layout.fillWidth: true } // распорка прижимает кнопку вправо

                    PanelButton {
                        text: qsTr("Закрыть")
                        accent: Theme.panel
                        textColor: Theme.text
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