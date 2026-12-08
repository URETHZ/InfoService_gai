pragma Singleton
import QtQuick

// Глобальная палитра приложения (singleton модуля Gai).
// Использование: import Gai -> color: Theme.card / Theme.text / Theme.accent.
// Переключение: Theme.setMode("dark" | "light") или Theme.toggle().
QtObject {
    id: theme

    // Режим темы: "dark" | "light"
    property string mode: "dark"

    readonly property bool isDark: mode === "dark"
    readonly property bool isLight: mode === "light"

    function setMode(value) {
        if (value === "dark" || value === "light")
            mode = value;
    }

    function toggle() {
        mode = isDark ? "light" : "dark";
    }

    // ---------- шрифт ----------
    // Выбранный в настройках базовый размер (10..22 px); 14 - исходный вид
    property int fontSize: 14

    function setFontSize(value) {
        const n = Number(value)
        if (n >= 10 && n <= 22)
            fontSize = n
    }

    // Размер с учётом настройки: base - размер при базовых 14 px
    function fs(base) {
        return Math.max(8, base + fontSize - 14)
    }

    // ---------- поверхности ----------
    readonly property color workspace:   isDark ? "#1e1e1e" : "#f3f3f3" // фон рабочей области (под узором)
    readonly property color card:        isDark ? "#252526" : "#ffffff" // карточки страниц
    readonly property color panel:       isDark ? "#2d2d30" : "#f7f7f7" // вкладки, панели, кнопки
    readonly property color panelAlt:    isDark ? "#333333" : "#ececec" // левая панель General
    readonly property color topBar:      isDark ? "#2c2d30" : "#e5e5e5"
    readonly property color statusBar:   isDark ? "#1a1a1a" : "#e1e1e1"
    readonly property color inputBg:     isDark ? "#1e1e1e" : "#ffffff"

    // ---------- границы и разделители ----------
    readonly property color border:        isDark ? "#45464a" : "#c8c8c8"
    readonly property color borderStrong:  isDark ? "#5a5b60" : "#9a9a9a"
    readonly property color separatorSoft: isDark ? "#2a2a2d" : "#e5e5e5"

    // ---------- текст ----------
    readonly property color text:         isDark ? "#d4d4d4" : "#1f1f1f"
    readonly property color textMuted:    isDark ? "#8b8b8b" : "#6a6a6a"
    readonly property color textDisabled: isDark ? "#6b6b6f" : "#a0a0a0"
    readonly property color onaccent:     "#ffffff"

    // ---------- акцент и состояния ----------
    readonly property color accent:        isDark ? "#0078d4" : "#0078d4"
    readonly property color accentHover:   isDark ? "#0056b3" : "#106ebe"
    readonly property color accentPressed: isDark ? "#004578" : "#005a9e"
    readonly property color accentSoft:    isDark ? "#04395e" : "#cce4f7" // выделение в списках/комбо
    readonly property color hover:         isDark ? "#323236" : "#e9e9e9"
    readonly property color selected:      isDark ? "#37373d" : "#e0e0e0"

    // ---------- статусы ----------
    readonly property color success:      isDark ? "#89d185" : "#107c10"
    readonly property color warning:      isDark ? "#cca700" : "#9d5d00"
    readonly property color danger:       isDark ? "#f14c4c" : "#d13438" // текст ошибок
    readonly property color dangerButton: isDark ? "#a1260d" : "#d13438" // accent для опасных кнопок

    // ---------- скроллбары ----------
    readonly property color scrollTrack:        isDark ? "#232326" : "#ececec"
    readonly property color scrollThumb:        isDark ? "#45464a" : "#c8c8c8"
    readonly property color scrollThumbHover:   isDark ? "#5a5b60" : "#a6a6a6"
    readonly property color scrollThumbPressed: isDark ? "#6a6b70" : "#8a8a8a"

    readonly property color textSoft: isDark ? "#bfbfbf" : "#3a3a3a"
    readonly property color control:  isDark ? "#3a3d41" : "#e5e5e5"

    readonly property color rowEven: isDark ? "#333333" : "#ececec" // чётные строки
    readonly property color rowOdd:  isDark ? "#2a2a2a" : "#f7f7f7" // нечётные строки
    readonly property color rowHover: isDark ? "#3a3d41" : "#e0e7ef" // наведение на строку

    // ---------- поверхности вне темы: левая панель инструментов всегда тёмная ----------
    readonly property color rail:     isDark ? "#333333" : "#6a6a6a" // фон панели (обе темы)
    readonly property color railDown: "#454545" // нажатие на кнопку панели
    readonly property color railText: "#cccccc" // текст подсказок на панели

    // ---------- общие метрики (чтобы страницы были одинаковыми) ----------
    readonly property int pageMargin: 8
    readonly property int radiusCard: 10
    readonly property int radiusControl: 6


}