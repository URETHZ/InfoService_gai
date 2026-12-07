import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Gai

// Панель поверх всего модуля: вокруг неё страница затемняется (у границы панели
// непрозрачно, на половине пути до края - уже прозрачно), клик мимо панели = отмена.
// Используется для добавления/изменения/удаления записей и для выгрузки отчётов.
// Занимает весь родитель (anchors.fill: parent задаёт страница).
//
//   EditorOverlay {
//       open: page.editorOpen
//       onCancelRequested: page.closeEditor()
//       content: Component { RowLayout { ... поля и кнопки ... } }
//   }
Item {
    id: root
    property bool open: false
    property Component content   // корень - RowLayout с полями и кнопками
    property color overlayColor: Theme.isDark ? "#1e1e1e" : "#f0f0f0"  // цвет затемнения по теме
    readonly property alias panel: panel
    readonly property Item contentItem: loader.item
    signal cancelRequested()
    z: 100
    opacity: open ? 1 : 0
    visible: open || opacity > 0
    Behavior on opacity { NumberAnimation { duration: 120 } }

    // Клик мимо полей и кнопок = «Отмена». Он же не пускает клики к таблице под слоем
    MouseArea {
        anchors.fill: parent
        onClicked: root.cancelRequested()
    }

    // Затемнение вокруг панели: у её границы непрозрачное, к краю модуля исчезает,
    // а на половине пути уже полностью прозрачное
    Canvas {
        id: halo
        anchors.fill: parent
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        Connections {
            target: panel
            function onXChanged() { halo.requestPaint() }
            function onYChanged() { halo.requestPaint() }
            function onWidthChanged() { halo.requestPaint() }
            function onHeightChanged() { halo.requestPaint() }
        }
        onVisibleChanged: if (visible) requestPaint()
        onPaint: {
            const ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            const x = panel.x, y = panel.y
            const w = panel.width, h = panel.height
            // ширина затухания с каждой стороны - половина зазора до края модуля
            const fl = x / 2
            const fr = (width - x - w) / 2
            const ft = y / 2
            const fb = (height - y - h) / 2

            // Цвет затемнения из свойства overlayColor
            const baseColor = Qt.color(root.overlayColor)
            const opaque = `rgba(${Math.round(baseColor.r * 255)}, ${Math.round(baseColor.g * 255)}, ${Math.round(baseColor.b * 255)}, 1)`
            const clear = `rgba(${Math.round(baseColor.r * 255)}, ${Math.round(baseColor.g * 255)}, ${Math.round(baseColor.b * 255)}, 0)`

            function band(x0, y0, x1, y1, rx, ry, rw, rh) {
                if (rw <= 0 || rh <= 0)
                    return
                const g = ctx.createLinearGradient(x0, y0, x1, y1)
                g.addColorStop(0, opaque)
                g.addColorStop(1, clear)
                ctx.fillStyle = g
                ctx.fillRect(rx, ry, rw, rh)
            }
            // угол: эллипс с центром в углу панели, ax и ay - его полуоси
            function corner(cx, cy, ax, ay, qx, qy) {
                if (ax <= 0 || ay <= 0)
                    return
                ctx.save()
                ctx.beginPath()
                ctx.rect(qx < 0 ? cx - ax : cx, qy < 0 ? cy - ay : cy, ax, ay)
                ctx.clip()
                ctx.translate(cx, cy)
                ctx.scale(ax, ay)
                const g = ctx.createRadialGradient(0, 0, 0, 0, 0, 1)
                g.addColorStop(0, opaque)
                g.addColorStop(1, clear)
                ctx.fillStyle = g
                ctx.fillRect(-1, -1, 2, 2)
                ctx.restore()
            }
            ctx.fillStyle = opaque
            ctx.fillRect(x, y, w, h)
            band(x, 0, x - fl, 0, x - fl, y, fl, h)                 // слева
            band(x + w, 0, x + w + fr, 0, x + w, y, fr, h)          // справа
            band(0, y, 0, y - ft, x, y - ft, w, ft)                 // сверху
            band(0, y + h, 0, y + h + fb, x, y + h, w, fb)          // снизу
            corner(x, y, fl, ft, -1, -1)
            corner(x + w, y, fr, ft, 1, -1)
            corner(x, y + h, fl, fb, -1, 1)
            corner(x + w, y + h, fr, fb, 1, 1)
        }
    }

    // Панель с полями и кнопками. Её фон не пропускает клики, но клик по пустому
    // месту панели доходит до слоя ниже и тоже закрывает панель
    Rectangle {
        id: panel
        width: Math.min(root.width - 32, (loader.item ? loader.item.implicitWidth : 0) + 32)
        height: (loader.item ? loader.item.implicitHeight : 0) + 32
        x: Math.round((root.width - width) / 2)
        y: Math.round((root.height - height) / 2)
        color: Theme.card
        radius: 10
        border.width: 1
        border.color: Theme.border
        Loader {
            id: loader
            anchors.fill: parent
            anchors.margins: 16
            sourceComponent: root.content
        }
    }
}