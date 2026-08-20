package perplexica.design;

import perplexica.design.Tokens.ThemeMode;

/**
    The component layer's rules, emitted from `Tokens` exactly like the token
    rules are.

    Separate from `Stylesheet` for reading, not for layering: `Stylesheet.emit`
    concatenates it, so there is still one entry point and the orphan-value
    oracles cover every component rule without being taught about components at
    all. A hand-typed color or length here fails the same three assertions a
    hand-typed token would.

    Selectors are built from `StyleClass` rather than written out, so the rule
    and the `styleNames` that reaches for it cannot drift apart -- see
    `StyleClass` for why that particular bug is worth designing away.

    Pure, and imports no `haxe.ui`: the components do, but their *appearance*
    does not have to, which keeps this on the interpreter side of the seam with
    the rest of the design logic.

    Only properties `haxe.ui.styles.Style` resolves appear here, and only the
    shorthands `styles/elements/RuleElement.hx` expands (`padding`, `border`,
    `cursor`, `animation`). Note `padding` handles 1, 2 and 4 values and
    silently drops 3.
**/
class ComponentStyles {
    /** `.name` — a class selector, so the name is never spelled twice. **/
    static inline function sel(name:String):String {
        return "." + name;
    }

    /** Builds the component rules for `mode`. **/
    public static function emit(mode:ThemeMode):String {
        inline function c(role:Tokens.Themed):String {
            return Stylesheet.color(role, mode);
        }
        inline function px(v:Float):String {
            return Stylesheet.px(v);
        }

        var out = new StringBuf();

        // ---- Button ------------------------------------------------------
        // Sized by padding rather than a height token: a control's height is a
        // consequence of its content and padding, and pinning it would be wrong
        // the moment the type scale moves.
        out.add(sel(StyleClass.BTN) + " {\n");
        out.add("    padding: " + px(Tokens.spaceSm) + " " + px(Tokens.spaceLg) + ";\n");
        out.add("    border-radius: " + px(Tokens.radiusSm) + ";\n");
        out.add("    font-size: " + px(Tokens.fontBody) + ";\n");
        out.add("    cursor: pointer;\n");
        out.add("}\n\n");

        out.add(sel(StyleClass.BTN_PRIMARY) + " {\n");
        out.add("    background-color: " + c(Tokens.accent) + ";\n");
        out.add("    color: " + c(Tokens.accentText) + ";\n");
        out.add("    border: " + px(Tokens.borderThin) + " solid " + c(Tokens.accent) + ";\n");
        out.add("}\n\n");
        out.add(sel(StyleClass.BTN_PRIMARY) + ":hover { background-color: " + c(Tokens.accentHover)
            + "; border-color: " + c(Tokens.accentHover) + "; }\n\n");

        out.add(sel(StyleClass.BTN_SECONDARY) + " {\n");
        out.add("    background-color: " + c(Tokens.surface) + ";\n");
        out.add("    color: " + c(Tokens.textPrimary) + ";\n");
        out.add("    border: " + px(Tokens.borderThin) + " solid " + c(Tokens.borderStrong) + ";\n");
        out.add("}\n\n");
        out.add(sel(StyleClass.BTN_SECONDARY) + ":hover { background-color: "
            + c(Tokens.surfaceRaised) + "; }\n\n");

        // Ghost reaches transparency through `background-opacity`: there is no
        // "none" for `background-color`, and painting `bg` instead would show a
        // hard rectangle the moment the button sits on a raised surface.
        out.add(sel(StyleClass.BTN_GHOST) + " {\n");
        out.add("    background-opacity: 0;\n");
        out.add("    color: " + c(Tokens.accent) + ";\n");
        out.add("}\n\n");
        out.add(sel(StyleClass.BTN_GHOST) + ":hover { background-opacity: 1; background-color: "
            + c(Tokens.surfaceRaised) + "; }\n\n");

        out.add(sel(StyleClass.BTN_DANGER) + " {\n");
        out.add("    background-color: " + c(Tokens.danger) + ";\n");
        out.add("    color: " + c(Tokens.textInverse) + ";\n");
        out.add("}\n\n");

        // `:disabled` is a real HaxeUI pseudo-class, so this is the same
        // mechanism as `:hover` rather than a class the code-behind toggles.
        out.add(sel(StyleClass.BTN) + ":disabled { opacity: 0.5; cursor: default; }\n\n");

        // ---- Chip --------------------------------------------------------
        out.add(sel(StyleClass.CHIP) + " {\n");
        out.add("    padding: " + px(Tokens.spaceXs) + " " + px(Tokens.spaceMd) + ";\n");
        out.add("    border-radius: " + px(Tokens.radiusPill) + ";\n");
        out.add("    font-size: " + px(Tokens.fontSmall) + ";\n");
        out.add("    background-color: " + c(Tokens.surfaceRaised) + ";\n");
        out.add("    color: " + c(Tokens.textSecondary) + ";\n");
        out.add("    border: " + px(Tokens.borderThin) + " solid " + c(Tokens.borderSubtle) + ";\n");
        out.add("    cursor: pointer;\n");
        out.add("}\n\n");
        out.add(sel(StyleClass.CHIP) + ":hover { border-color: " + c(Tokens.borderStrong) + "; }\n");

        out.add(sel(StyleClass.CHIP_SELECTED) + " {\n");
        out.add("    background-color: " + c(Tokens.accent) + ";\n");
        out.add("    color: " + c(Tokens.accentText) + ";\n");
        out.add("    border-color: " + c(Tokens.accent) + ";\n");
        out.add("}\n\n");
        // Restated for the selected chip rather than left to the cascade: the
        // unselected `:hover` above is the more specific selector, so without
        // this a selected chip loses its accent border to a grey one for as
        // long as the pointer is over it.
        out.add(sel(StyleClass.CHIP_SELECTED) + ":hover { border-color: "
            + c(Tokens.accentHover) + "; }\n\n");

        // ---- Card --------------------------------------------------------
        out.add(sel(StyleClass.CARD) + " {\n");
        out.add("    background-color: " + c(Tokens.surface) + ";\n");
        out.add("    border: " + px(Tokens.borderThin) + " solid " + c(Tokens.borderSubtle) + ";\n");
        out.add("    border-radius: " + px(Tokens.radiusLg) + ";\n");
        out.add("    padding: " + px(Tokens.spaceLg) + ";\n");
        out.add("    vertical-spacing: " + px(Tokens.spaceSm) + ";\n");
        out.add("}\n\n");
        out.add(sel(StyleClass.CARD_INTERACTIVE) + " { cursor: pointer; }\n");
        out.add(sel(StyleClass.CARD_INTERACTIVE) + ":hover { border-color: "
            + c(Tokens.borderStrong) + "; }\n\n");
        out.add(sel(StyleClass.CARD_TITLE) + " { font-size: " + px(Tokens.fontHeading)
            + "; font-bold: true; color: " + c(Tokens.textPrimary) + "; }\n");
        out.add(sel(StyleClass.CARD_BODY) + " { font-size: " + px(Tokens.fontBody)
            + "; color: " + c(Tokens.textSecondary) + "; word-wrap: true; }\n\n");

        // ---- ModeSelector ------------------------------------------------
        // A segmented control: one bordered track, options painted by whether
        // the caller's `mode` matches. Nothing here stores the selection --
        // see `components/ModeSelector`.
        out.add(sel(StyleClass.MODE_SELECTOR) + " {\n");
        out.add("    background-color: " + c(Tokens.surfaceRaised) + ";\n");
        out.add("    border: " + px(Tokens.borderThin) + " solid " + c(Tokens.borderSubtle) + ";\n");
        out.add("    border-radius: " + px(Tokens.radiusMd) + ";\n");
        out.add("    padding: " + px(Tokens.spaceXs) + ";\n");
        out.add("    horizontal-spacing: " + px(Tokens.spaceXs) + ";\n");
        out.add("}\n\n");

        out.add(sel(StyleClass.MODE_OPTION) + " {\n");
        out.add("    padding: " + px(Tokens.spaceXs) + " " + px(Tokens.spaceMd) + ";\n");
        out.add("    border-radius: " + px(Tokens.radiusSm) + ";\n");
        out.add("    font-size: " + px(Tokens.fontSmall) + ";\n");
        out.add("    color: " + c(Tokens.textSecondary) + ";\n");
        out.add("    background-opacity: 0;\n");
        out.add("    cursor: pointer;\n");
        out.add("}\n\n");
        out.add(sel(StyleClass.MODE_OPTION) + ":hover { color: " + c(Tokens.textPrimary) + "; }\n");

        out.add(sel(StyleClass.MODE_OPTION_SELECTED) + " {\n");
        out.add("    background-opacity: 1;\n");
        out.add("    background-color: " + c(Tokens.surface) + ";\n");
        out.add("    color: " + c(Tokens.textPrimary) + ";\n");
        out.add("}\n\n");

        // ---- EmptyState --------------------------------------------------
        out.add(sel(StyleClass.EMPTY_STATE) + " {\n");
        out.add("    padding: " + px(Tokens.space2xl) + ";\n");
        out.add("    vertical-spacing: " + px(Tokens.spaceSm) + ";\n");
        out.add("    horizontal-align: center;\n");
        out.add("    text-align: center;\n");
        out.add("}\n\n");
        out.add(sel(StyleClass.EMPTY_STATE_TITLE) + " { font-size: " + px(Tokens.fontTitle)
            + "; font-bold: true; color: " + c(Tokens.textPrimary) + "; }\n");
        out.add(sel(StyleClass.EMPTY_STATE_BODY) + " { font-size: " + px(Tokens.fontBody)
            + "; color: " + c(Tokens.textMuted) + "; word-wrap: true; }\n\n");

        // ---- Skeleton ----------------------------------------------------
        // The pulse runs on opacity rather than swapping background colors,
        // because a two-color pulse needs a second skeleton token whose only
        // job is to be "the other one" -- a value with no design meaning.
        out.add("@keyframes perplexica-pulse {\n");
        out.add("    from { opacity: 1; }\n");
        out.add("    to { opacity: 0.4; }\n");
        out.add("}\n\n");

        out.add(sel(StyleClass.SKELETON) + " {\n");
        out.add("    background-color: " + c(Tokens.skeleton) + ";\n");
        out.add("    border-radius: " + px(Tokens.radiusSm) + ";\n");
        out.add("    animation: perplexica-pulse " + Stylesheet.num(Tokens.durationSlow) + "s "
            + Tokens.easingStandard + " " + Stylesheet.num(Tokens.durationInstant)
            + "s infinite alternate;\n");
        out.add("}\n\n");

        // A skeleton line stands in for a line of body text, so its height is
        // the body font size rather than a size token invented for it.
        out.add(sel(StyleClass.SKELETON_LINE) + " { height: " + px(Tokens.fontBody) + "; }\n");
        out.add(sel(StyleClass.SKELETON_TITLE) + " { height: " + px(Tokens.fontTitle) + "; }\n");

        return out.toString();
    }
}
