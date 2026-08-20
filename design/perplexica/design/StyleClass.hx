package perplexica.design;

/**
    The style class names the component layer paints with.

    These exist so that the emitter's selector and the code-behind's
    `styleNames` are *the same string*, not two strings that have to agree. A
    misspelled class is otherwise the worst kind of design bug: nothing throws,
    nothing fails to compile, the rule simply never matches and the component
    renders unstyled until a human happens to look at it.

    `all` closes the loop from the other side -- the suite asserts every name
    here has a rule in the emitted sheet, so a class that components reference
    but the emitter never defines fails on the interpreter rather than in a
    browser.

    The `pplx-` prefix keeps these off HaxeUI's own class names. `.card` and
    `.button` are live in the default backend themes, and an unprefixed rule
    would race one of theirs at identical specificity.
**/
class StyleClass {
    // Button
    public static inline final BTN = "pplx-btn";
    public static inline final BTN_PRIMARY = "pplx-btn-primary";
    public static inline final BTN_SECONDARY = "pplx-btn-secondary";
    public static inline final BTN_GHOST = "pplx-btn-ghost";
    public static inline final BTN_DANGER = "pplx-btn-danger";

    // Chip
    public static inline final CHIP = "pplx-chip";
    public static inline final CHIP_SELECTED = "pplx-chip-selected";

    // Card
    public static inline final CARD = "pplx-card";
    public static inline final CARD_INTERACTIVE = "pplx-card-interactive";
    public static inline final CARD_TITLE = "pplx-card-title";
    public static inline final CARD_BODY = "pplx-card-body";

    // ModeSelector
    public static inline final MODE_SELECTOR = "pplx-mode-selector";
    public static inline final MODE_OPTION = "pplx-mode-option";
    public static inline final MODE_OPTION_SELECTED = "pplx-mode-option-selected";

    // EmptyState
    public static inline final EMPTY_STATE = "pplx-empty-state";
    public static inline final EMPTY_STATE_TITLE = "pplx-empty-state-title";
    public static inline final EMPTY_STATE_BODY = "pplx-empty-state-body";

    // Skeleton
    public static inline final SKELETON = "pplx-skeleton";
    public static inline final SKELETON_LINE = "pplx-skeleton-line";
    public static inline final SKELETON_TITLE = "pplx-skeleton-title";

    /**
        Every component class, for the "defined by the emitter" oracle.

        Listed rather than derived, because Haxe has no reflection over `inline
        final` at runtime -- and a name absent from this list is exactly the
        omission the oracle exists to catch, so the list being hand-maintained
        is the thing under test rather than a weakness in it.
    **/
    public static final all:Array<String> = [
        BTN, BTN_PRIMARY, BTN_SECONDARY, BTN_GHOST, BTN_DANGER,
        CHIP, CHIP_SELECTED,
        CARD, CARD_INTERACTIVE, CARD_TITLE, CARD_BODY,
        MODE_SELECTOR, MODE_OPTION, MODE_OPTION_SELECTED,
        EMPTY_STATE, EMPTY_STATE_TITLE, EMPTY_STATE_BODY,
        SKELETON, SKELETON_LINE, SKELETON_TITLE,
    ];
}
