package perplexica.test;

import perplexica.design.ComponentStyles;
import perplexica.design.StyleClass;
import perplexica.design.Stylesheet;
import perplexica.design.Tokens.ThemeMode;
import perplexica.state.State.Mode;
import utest.Assert;
import utest.Test;

/**
 * Component-layer style tests.
 *
 * The orphan-value oracles in `TestTokens` already cover these rules -- they
 * scan `Stylesheet.emit`, and the component sheet is concatenated into it, so
 * a hand-typed color or length in a component rule fails there with no wiring
 * here. What this file adds is the pair of checks those oracles cannot make:
 * that the *names* on both sides of the sheet line up.
 *
 * The two directions catch different bugs and both are silent failures without
 * a test. A class the components reference but the emitter never defines
 * renders unstyled. A rule the emitter defines for a class no component can
 * name is dead CSS, and worse, it means `StyleClass.all` is not the complete
 * inventory the forward check depends on.
 */
class TestComponentStyles extends Test {
    static final MODES:Array<ThemeMode> = [Light, Dark];

    /**
     * Whether `css` defines a rule for exactly `name`.
     *
     * The boundary check is the whole point: `.pplx-btn` is a prefix of
     * `.pplx-btn-primary`, so a plain `indexOf` would report `BTN` as defined
     * on the strength of a rule that only ever paints primaries.
     */
    static function definesClass(css:String, name:String):Bool {
        var needle = "." + name;
        var from = 0;
        while (true) {
            var at = css.indexOf(needle, from);
            if (at == -1) {
                return false;
            }
            var after = css.charAt(at + needle.length);
            // A selector ends at a block, a pseudo-class, a combinator, or a list.
            if (after == " " || after == "{" || after == ":" || after == "," || after == "\n") {
                return true;
            }
            from = at + needle.length;
        }
    }

    /** Every class selector appearing in the component sheet. **/
    static function selectorsIn(css:String):Array<String> {
        var found = [];
        var pattern = ~/\.(pplx-[a-z0-9-]+)/;
        var rest = css;
        while (pattern.match(rest)) {
            var name = pattern.matched(1);
            if (found.indexOf(name) == -1) {
                found.push(name);
            }
            rest = pattern.matchedRight();
        }
        return found;
    }

    // ---- the two directions ----------------------------------------------

    /**
     * Forward: every name a component can reach for has a rule behind it.
     *
     * This is the check that makes `StyleClass` worth having. Components apply
     * these names by constant, so the string cannot be misspelled -- but a
     * constant whose rule was never written is still an unstyled component,
     * and nothing about that fails to compile.
     */
    function testEveryComponentClassHasARuleInBothThemes() {
        for (mode in MODES) {
            var css = Stylesheet.emit(mode);
            for (name in StyleClass.all) {
                Assert.isTrue(
                    definesClass(css, name),
                    'no rule for .${name} in the ${mode} sheet'
                );
            }
        }
    }

    /**
     * Reverse: every rule the component sheet defines is a name a component can
     * actually name. Keeps `StyleClass.all` the complete inventory that the
     * forward check assumes it is.
     */
    function testEveryComponentRuleIsAListedClass() {
        for (mode in MODES) {
            for (name in selectorsIn(ComponentStyles.emit(mode))) {
                Assert.contains(name, StyleClass.all, 'rule .${name} is not in StyleClass.all');
            }
        }
    }

    /** The prefix is load-bearing -- see `StyleClass`. An unprefixed name would race HaxeUI's own theme. **/
    function testEveryComponentClassIsPrefixed() {
        for (name in StyleClass.all) {
            Assert.isTrue(StringTools.startsWith(name, "pplx-"), '${name} is unprefixed');
        }
    }

    function testNoComponentClassIsListedTwice() {
        var seen = [];
        for (name in StyleClass.all) {
            Assert.isFalse(seen.indexOf(name) != -1, 'duplicate class ${name}');
            seen.push(name);
        }
    }

    // ---- mode totality ---------------------------------------------------

    /**
     * A total switch, so adding a `Mode` stops compiling *here* until this list
     * grows -- and the assertion then fails until `Mode.all` grows too.
     *
     * That chain is the point. `ModeSelector` builds one segment per entry in
     * `Mode.all`, so a mode missing from that list is a mode with no way to
     * select it: no error, no crash, just a selector quietly missing a segment.
     * The compiler cannot see the omission on its own because `Mode.all` is a
     * plain array; this makes it impossible to add a mode without being walked
     * into the array that needs updating.
     */
    static function everyModeDeclared():Array<Mode> {
        return [Speed, Balanced, Quality].map(m -> switch (m) {
            case Speed: Speed;
            case Balanced: Balanced;
            case Quality: Quality;
        });
    }

    function testModeAllListsEveryDeclaredMode() {
        var declared = everyModeDeclared();
        Assert.equals(declared.length, Mode.all.length);
        for (m in declared) {
            Assert.contains(m, Mode.all, 'Mode.all is missing ${m}');
        }
    }
}
