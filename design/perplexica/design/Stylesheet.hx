package perplexica.design;

import perplexica.design.Tokens.Role;
import perplexica.design.Tokens.Shadow;
import perplexica.design.Tokens.Themed;
import perplexica.design.Tokens.ThemeMode;

/**
    Emits the HaxeUI stylesheet for a theme from `Tokens`.

    There is one emitted sheet, not one per backend. `haxe.ui.styles.Style` is
    resolved in haxeui-core and each backend maps that resolved struct onto its
    own surface (`haxeui-html5` writes `element.style`; `haxeui-openfl` draws),
    so the stylesheet language *is* the portability layer. Emitting a separate
    web and OpenFL theme would emit the same values twice and call the
    duplication cross-platform support.

    Values are emitted fully resolved rather than as HaxeUI `$vars`, because
    `haxe.ui.styles.Parser` substitutes vars textually at parse time: a var is
    baked into a rule when that rule parses, so re-pointing it later restyles
    nothing. Re-emitting the whole sheet is what makes a runtime theme switch
    actually take.

    This module is pure and imports no `haxe.ui`, so the interpreter suite can
    assert on its output directly.
**/
class Stylesheet {
    /** Resolves a themed color to the value this mode uses. **/
    public static function resolve(c:Themed, mode:ThemeMode):Int {
        return switch (mode) {
            case Light: c.light;
            case Dark: c.dark;
        };
    }

    /** `0x4F46E5` -> `#4f46e5`. Zero-padded, because `#4f46e` is a parse error. **/
    public static function hex(value:Int):String {
        return "#" + StringTools.hex(value, 6).toLowerCase();
    }

    /**
        Formats a number for CSS.

        Deliberately thin. An earlier version normalized integral floats, on the
        assumption that `Std.string(999.0)` might render as `999.0` somewhere
        and feed the parser a length it would reject. Probing interp, js, and
        cpp -- the iOS target language -- showed all three print `999`, so that
        guard was defending against a hazard that does not exist.

        It stays as a named seam rather than an inlined `Std.string` because the
        emitted lengths and the token oracles must format identically, and this
        is the single point that guarantees it.
    **/
    public static function num(value:Float):String {
        return Std.string(value);
    }

    /** Public because `ComponentStyles` emits lengths through the same seam. **/
    public static function px(value:Float):String {
        return num(value) + "px";
    }

    /** A themed role as the hex literal this mode uses. **/
    public static function color(role:Themed, mode:ThemeMode):String {
        return hex(resolve(role, mode));
    }

    /** `filter: drop-shadow(distance, angle, color, alpha, blurX, blurY, strength, quality, inner)`. **/
    static function dropShadow(s:Shadow, mode:ThemeMode):String {
        return "drop-shadow(" + num(s.distance) + ", " + num(s.angle) + ", "
            + hex(resolve(s.color, mode)) + ", " + num(s.alpha) + ", "
            + num(s.blur) + ", " + num(s.blur) + ", 1, 1, false)";
    }

    /** The stylesheet name this sheet occupies in `Toolkit.styleSheet`. **/
    public static final SHEET_NAME:String = "perplexica-tokens";

    /**
        Builds the full stylesheet for `mode`: token rules, then the component
        rules from `ComponentStyles`.

        Composed here rather than parsed as a second sheet so that there stays
        exactly one entry point. The orphan-value oracles scan whatever this
        returns, so the component layer inherited all three of them the moment
        it was concatenated -- no per-component test wiring, and a hand-typed
        value in a component rule fails the same assertion a hand-typed token
        would.
    **/
    public static function emit(mode:ThemeMode):String {
        return tokenRules(mode) + "\n" + ComponentStyles.emit(mode);
    }

    /** The token-derived rules: surfaces, text roles, accents, elevation, motion. **/
    static function tokenRules(mode:ThemeMode):String {
        inline function c(role:Themed):String {
            return hex(resolve(role, mode));
        }

        var out = new StringBuf();

        out.add(".perplexica-root {\n");
        out.add("    background-color: " + c(Tokens.bg) + ";\n");
        out.add("    color: " + c(Tokens.textPrimary) + ";\n");
        out.add("    font-size: " + px(Tokens.fontBody) + ";\n");
        out.add("}\n\n");

        // Surfaces
        out.add(".surface {\n");
        out.add("    background-color: " + c(Tokens.surface) + ";\n");
        out.add("    border: " + px(Tokens.borderThin) + " solid " + c(Tokens.borderSubtle) + ";\n");
        out.add("    border-radius: " + px(Tokens.radiusMd) + ";\n");
        out.add("    padding: " + px(Tokens.spaceLg) + ";\n");
        out.add("}\n\n");

        out.add(".surface-raised {\n");
        out.add("    background-color: " + c(Tokens.surfaceRaised) + ";\n");
        out.add("    border: " + px(Tokens.borderThin) + " solid " + c(Tokens.borderStrong) + ";\n");
        out.add("    border-radius: " + px(Tokens.radiusMd) + ";\n");
        out.add("}\n\n");

        // Text roles
        out.add(".text-primary { color: " + c(Tokens.textPrimary) + "; }\n");
        out.add(".text-secondary { color: " + c(Tokens.textSecondary) + "; }\n");
        out.add(".text-muted { color: " + c(Tokens.textMuted) + "; }\n");
        out.add(".text-inverse { color: " + c(Tokens.textInverse) + "; }\n\n");

        out.add(".text-display { font-size: " + px(Tokens.fontDisplay) + "; font-bold: true; }\n");
        out.add(".text-title { font-size: " + px(Tokens.fontTitle) + "; font-bold: true; }\n");
        out.add(".text-heading { font-size: " + px(Tokens.fontHeading) + "; font-bold: true; }\n");
        out.add(".text-body { font-size: " + px(Tokens.fontBody) + "; }\n");
        out.add(".text-small { font-size: " + px(Tokens.fontSmall) + "; }\n");
        out.add(".text-caption { font-size: " + px(Tokens.fontCaption) + "; }\n\n");

        // Accent + status
        out.add(".accent-fill {\n");
        out.add("    background-color: " + c(Tokens.accent) + ";\n");
        out.add("    color: " + c(Tokens.accentText) + ";\n");
        out.add("    border-radius: " + px(Tokens.radiusSm) + ";\n");
        out.add("}\n\n");

        out.add(".accent-fill:hover { background-color: " + c(Tokens.accentHover) + "; }\n");
        out.add(".accent-text { color: " + c(Tokens.accent) + "; }\n");
        out.add(".danger-text { color: " + c(Tokens.danger) + "; }\n");
        out.add(".success-text { color: " + c(Tokens.success) + "; }\n");
        out.add(".warning-text { color: " + c(Tokens.warning) + "; }\n\n");

        out.add(".focus-ring { border: " + px(Tokens.borderThick) + " solid "
            + c(Tokens.focusRing) + "; }\n\n");

        // Citations carry their own hue so they read as tappable inside prose
        // without competing with buttons.
        out.add(".citation {\n");
        out.add("    color: " + c(Tokens.citation) + ";\n");
        out.add("    cursor: pointer;\n");
        out.add("    font-size: " + px(Tokens.fontSmall) + ";\n");
        out.add("}\n\n");

        out.add(".citation:hover { color: " + c(Tokens.citationActive) + "; }\n");
        out.add(".citation.active { color: " + c(Tokens.citationActive) + "; }\n\n");

        out.add(".skeleton {\n");
        out.add("    background-color: " + c(Tokens.skeleton) + ";\n");
        out.add("    border-radius: " + px(Tokens.radiusSm) + ";\n");
        out.add("}\n\n");

        // Elevation
        out.add(".elevation-low { filter: " + dropShadow(Tokens.elevationLow, mode) + "; }\n");
        out.add(".elevation-medium { filter: " + dropShadow(Tokens.elevationMedium, mode) + "; }\n");
        out.add(".elevation-high { filter: " + dropShadow(Tokens.elevationHigh, mode) + "; }\n\n");

        // Motion
        out.add("@keyframes perplexica-fade-in {\n");
        out.add("    from { opacity: 0; }\n");
        out.add("    to { opacity: 1; }\n");
        out.add("}\n\n");

        out.add(".fade-in { animation: perplexica-fade-in " + num(Tokens.durationNormal)
            + "s " + Tokens.easingStandard + " " + num(Tokens.durationInstant) + "s 1; }\n");
        out.add(".fade-in-fast { animation: perplexica-fade-in " + num(Tokens.durationFast)
            + "s " + Tokens.easingStandard + " " + num(Tokens.durationInstant) + "s 1; }\n");
        out.add(".fade-in-slow { animation: perplexica-fade-in " + num(Tokens.durationSlow)
            + "s " + Tokens.easingStandard + " " + num(Tokens.durationInstant) + "s 1; }\n");

        return out.toString();
    }

    /**
        Every color literal the emitted sheet is allowed to contain, for `mode`.

        The orphan-literal test scans the output for `#rrggbb` and checks each
        against this set, so a hand-typed color in the emitter fails the suite
        rather than quietly becoming an untraceable theme value.
    **/
    public static function allowedColors(mode:ThemeMode):Array<String> {
        return [for (role in Tokens.colorRoles) hex(resolve(role.value, mode))];
    }
}
