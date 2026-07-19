package perplexica.test;

import perplexica.design.Stylesheet;
import perplexica.design.Tokens;
import perplexica.design.Tokens.ThemeMode;
import utest.Assert;
import utest.Test;

/**
 * Design token and stylesheet-emitter tests.
 *
 * Three kinds here. The *formatting* tests pin the two conversions that silently
 * corrupt a sheet when wrong (zero-padded hex, and integral floats that must not
 * emit `999.0px`). The *propagation* tests assert the sheet is genuinely derived
 * from the tokens rather than hand-written alongside them. The *oracle* tests are
 * the load-bearing ones: they scan the emitted output and hold every color,
 * length, and duration in it to a named token, which is the machine-checkable
 * form of the spec's "no orphan theme values".
 *
 * The oracles are not vacuous. They compare the emitter's output against the
 * token *lists*, so a value hand-typed into the emitter has nowhere to hide: it
 * appears in the output and is absent from the list.
 */
class TestTokens extends Test {
    static final MODES:Array<ThemeMode> = [Light, Dark];

    /** All capture-group-1 matches of `pattern` in `s`, in order. **/
    static function scan(pattern:EReg, s:String):Array<String> {
        var found = [];
        var rest = s;
        while (pattern.match(rest)) {
            found.push(pattern.matched(1));
            rest = pattern.matchedRight();
        }
        return found;
    }

    // ---- formatting ------------------------------------------------------

    /**
     * Zero-padding is not cosmetic: `#0b0d10` written as `#b0d10` is a
     * different length and a parse failure, and the darkest tokens in this
     * palette are exactly the ones with a leading zero byte.
     */
    function testHexZeroPadsToSixDigits() {
        Assert.equals("#000000", Stylesheet.hex(0x000000));
        Assert.equals("#0b0d10", Stylesheet.hex(0x0B0D10));
        Assert.equals("#4f46e5", Stylesheet.hex(0x4F46E5));
    }

    /**
     * Pins the target assumption the emitter rests on rather than a guard it
     * implements: integral floats stringify with no `.0` tail, so `radiusPill`
     * emits `999px` and not the `999.0px` the parser would reject.
     *
     * Verified by probe on interp, js, and cpp (the iOS target language) --
     * which is why `num` carries no normalization branch. This test only holds
     * the line on interp; the web/gallery/ios compiles are what would surface a
     * target that ever disagreed.
     */
    function testIntegralLengthsEmitWithoutADecimalTail() {
        Assert.equals("999", Stylesheet.num(999));
        Assert.equals("0", Stylesheet.num(0));
        Assert.equals("0.12", Stylesheet.num(0.12));
    }

    function testResolveSelectsThePerThemeSideOfARole() {
        Assert.equals(Tokens.accent.light, Stylesheet.resolve(Tokens.accent, Light));
        Assert.equals(Tokens.accent.dark, Stylesheet.resolve(Tokens.accent, Dark));
    }

    // ---- propagation -----------------------------------------------------

    /**
     * The spec's proof for this task, as a test: a token's value reaches the
     * emitted sheet for both themes. Asserting against the token rather than a
     * pinned hex is the point -- editing the token moves the assertion with it,
     * so what is actually being checked is that the sheet is *derived*.
     */
    function testEveryColorRoleReachesTheEmittedSheetInBothThemes() {
        for (mode in MODES) {
            var css = Stylesheet.emit(mode);
            for (role in Tokens.colorRoles) {
                var expected = Stylesheet.hex(Stylesheet.resolve(role.value, mode));
                Assert.isTrue(
                    css.indexOf(expected) != -1,
                    'role ${role.name} (${expected}) missing from ${mode} sheet'
                );
            }
        }
    }

    /**
     * Guards the failure the previous test cannot see: an emitter that ignored
     * its `mode` argument and emitted the light palette twice would satisfy
     * "every role appears" for light, and this catches it.
     */
    function testTheTwoThemesEmitDifferentSheets() {
        Assert.notEquals(Stylesheet.emit(Light), Stylesheet.emit(Dark));
    }

    /**
     * Stronger than sheet inequality: no *individual* role may collapse to the
     * same value in both themes. A single shared color is all it takes for one
     * surface to stay light while the rest of the UI goes dark.
     */
    function testNoColorRoleIsSharedBetweenThemes() {
        for (role in Tokens.colorRoles) {
            Assert.notEquals(
                role.value.light, role.value.dark,
                'role ${role.name} has the same value in both themes'
            );
        }
    }

    function testEmissionIsPure() {
        Assert.equals(Stylesheet.emit(Light), Stylesheet.emit(Light));
    }

    // ---- orphan-value oracles --------------------------------------------

    /**
     * Every `#rrggbb` in the output traces to a named color role.
     */
    function testEveryEmittedColorTracesToAToken() {
        for (mode in MODES) {
            var allowed = Stylesheet.allowedColors(mode);
            for (found in scan(~/(#[0-9a-f]{6})/, Stylesheet.emit(mode))) {
                Assert.contains(found, allowed, 'untraceable color ${found} in ${mode} sheet');
            }
        }
    }

    /**
     * Every `Npx` in the output traces to a named length token. This is the one
     * that caught the raw `1px`/`2px` border widths that were sitting in the
     * emitter before border-width tokens existed.
     */
    function testEveryEmittedLengthTracesToAToken() {
        var allowed = [for (v in Tokens.lengthTokens) Stylesheet.num(v)];
        for (mode in MODES) {
            for (found in scan(~/([0-9]+(?:\.[0-9]+)?)px/, Stylesheet.emit(mode))) {
                Assert.contains(found, allowed, 'untraceable length ${found}px in ${mode} sheet');
            }
        }
    }

    /**
     * Every `Ns` in the output traces to a named duration token -- including
     * the animation delay, which is why `durationInstant` is a real token
     * rather than a bare `0s` the oracle would have to be taught to ignore.
     */
    function testEveryEmittedDurationTracesToAToken() {
        var allowed = [for (v in Tokens.durationTokens) Stylesheet.num(v)];
        for (mode in MODES) {
            for (found in scan(~/([0-9]+(?:\.[0-9]+)?)s[ ;]/, Stylesheet.emit(mode))) {
                Assert.contains(found, allowed, 'untraceable duration ${found}s in ${mode} sheet');
            }
        }
    }
}
