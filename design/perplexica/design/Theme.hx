package perplexica.design;

import haxe.ui.Toolkit;
import perplexica.design.Tokens.ThemeMode;

/**
    Installs the emitted stylesheet into the running toolkit.

    This is the only module in `design/` that imports `haxe.ui`, which is what
    keeps `Tokens` and `Stylesheet` testable on `--interp` with no backend. All
    of the logic lives on the pure side of that seam; this is the adapter.

    A switch re-emits and re-parses the whole sheet rather than mutating values
    in place, because `haxe.ui.styles.Parser` bakes values into rules at parse
    time (see `Stylesheet`). `invalidateAll` restyles already-mounted
    components, so a toggle mid-stream restyles without a rebuild.
**/
class Theme {
    static var _current:ThemeMode = Light;

    public static var current(get, never):ThemeMode;
    static function get_current():ThemeMode {
        return _current;
    }

    public static function apply(mode:ThemeMode):Void {
        _current = mode;
        Toolkit.styleSheet.clear(Stylesheet.SHEET_NAME);
        Toolkit.styleSheet.parse(Stylesheet.emit(mode), Stylesheet.SHEET_NAME, true);
    }

    public static function toggle():Void {
        apply(switch (_current) {
            case Light: Dark;
            case Dark: Light;
        });
    }
}
