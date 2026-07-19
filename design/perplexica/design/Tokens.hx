package perplexica.design;

/**
    The single source of every visual primitive in the client.

    Nothing here imports `haxe.ui`: these are plain values, so the interpreter
    suite can exercise them and the emitter without a toolkit backend. The only
    module that touches `Toolkit` is `Theme`.
**/

/**
    A color that differs between the two themes.

    Every role is themed -- there is deliberately no such thing as a
    theme-independent color, because one is all it takes for a surface to stay
    light while everything around it goes dark.
**/
typedef Themed = { light:Int, dark:Int };

enum ThemeMode {
    Light;
    Dark;
}

/** A named color role, as consumed by the emitter and the orphan-literal oracle. **/
typedef Role = { name:String, value:Themed };

/**
    Elevation is carried as HaxeUI drop-shadow filter parameters rather than a
    CSS `box-shadow`, because `filter: drop-shadow(...)` is the form both
    backends actually resolve (`haxe.ui.filters.DropShadow`).
**/
typedef Shadow = { distance:Float, angle:Float, color:Themed, alpha:Float, blur:Float };

class Tokens {
    // ------------------------------------------------------------------
    // Color roles
    //
    // Dark-mode accents are lightened rather than reused: the light-mode
    // indigo does not carry enough contrast against the dark ground.
    // ------------------------------------------------------------------
    public static final bg:Themed = { light: 0xFCFCFD, dark: 0x0B0D10 };
    public static final surface:Themed = { light: 0xFFFFFF, dark: 0x14171C };
    public static final surfaceRaised:Themed = { light: 0xF6F7F9, dark: 0x1C2027 };

    public static final borderSubtle:Themed = { light: 0xE6E8EC, dark: 0x262B33 };
    public static final borderStrong:Themed = { light: 0xCDD1D8, dark: 0x39404A };

    public static final textPrimary:Themed = { light: 0x14171C, dark: 0xEDEFF2 };
    public static final textSecondary:Themed = { light: 0x4A515C, dark: 0xA8B0BC };
    public static final textMuted:Themed = { light: 0x7A828F, dark: 0x78808D };
    public static final textInverse:Themed = { light: 0xFFFFFF, dark: 0x0B0D10 };

    public static final accent:Themed = { light: 0x4F46E5, dark: 0x818CF8 };
    public static final accentHover:Themed = { light: 0x4338CA, dark: 0xA5B4FC };
    public static final accentText:Themed = { light: 0xFFFFFF, dark: 0x0B0D10 };

    public static final danger:Themed = { light: 0xDC2626, dark: 0xF87171 };
    public static final success:Themed = { light: 0x15803D, dark: 0x4ADE80 };
    public static final warning:Themed = { light: 0xB45309, dark: 0xFBBF24 };

    // Citations get their own hue rather than reusing `accent`: they sit inside
    // running prose and must read as tappable without competing with buttons.
    public static final citation:Themed = { light: 0x0E7490, dark: 0x22D3EE };
    public static final citationActive:Themed = { light: 0x0891B2, dark: 0x67E8F9 };

    public static final skeleton:Themed = { light: 0xEDEFF2, dark: 0x1C2027 };
    public static final focusRing:Themed = { light: 0x6366F1, dark: 0x818CF8 };
    public static final shadowCast:Themed = { light: 0x0B0D10, dark: 0x000000 };

    /**
        The authoritative role list.

        The emitter and the orphan-literal test both read colors through this,
        so a role that is used but never listed here surfaces as an unknown
        literal in the emitted sheet rather than drifting silently.
    **/
    public static final colorRoles:Array<Role> = [
        { name: "bg", value: bg },
        { name: "surface", value: surface },
        { name: "surface-raised", value: surfaceRaised },
        { name: "border-subtle", value: borderSubtle },
        { name: "border-strong", value: borderStrong },
        { name: "text-primary", value: textPrimary },
        { name: "text-secondary", value: textSecondary },
        { name: "text-muted", value: textMuted },
        { name: "text-inverse", value: textInverse },
        { name: "accent", value: accent },
        { name: "accent-hover", value: accentHover },
        { name: "accent-text", value: accentText },
        { name: "danger", value: danger },
        { name: "success", value: success },
        { name: "warning", value: warning },
        { name: "citation", value: citation },
        { name: "citation-active", value: citationActive },
        { name: "skeleton", value: skeleton },
        { name: "focus-ring", value: focusRing },
        { name: "shadow-cast", value: shadowCast },
    ];

    // ------------------------------------------------------------------
    // Type scale
    // ------------------------------------------------------------------
    public static final fontDisplay:Float = 28;
    public static final fontTitle:Float = 21;
    public static final fontHeading:Float = 17;
    public static final fontBody:Float = 15;
    public static final fontSmall:Float = 13;
    public static final fontCaption:Float = 12;

    // ------------------------------------------------------------------
    // Spacing scale
    // ------------------------------------------------------------------
    public static final spaceXs:Float = 4;
    public static final spaceSm:Float = 8;
    public static final spaceMd:Float = 12;
    public static final spaceLg:Float = 16;
    public static final spaceXl:Float = 24;
    public static final space2xl:Float = 32;

    // ------------------------------------------------------------------
    // Radii
    // ------------------------------------------------------------------
    public static final radiusSm:Float = 4;
    public static final radiusMd:Float = 8;
    public static final radiusLg:Float = 12;
    public static final radiusPill:Float = 999;

    // ------------------------------------------------------------------
    // Border widths
    //
    // Tokens rather than inline `1px`/`2px`: a border width is a size, and the
    // orphan-literal oracle holds every emitted length to a named token.
    // ------------------------------------------------------------------
    public static final borderThin:Float = 1;
    public static final borderThick:Float = 2;

    /**
        Every length the emitted sheet is allowed to express, in px.

        Same self-enforcing contract as `colorRoles`: a length used by the
        emitter but absent here surfaces as an untraceable literal and fails
        the suite.
    **/
    public static final lengthTokens:Array<Float> = [
        fontDisplay, fontTitle, fontHeading, fontBody, fontSmall, fontCaption,
        spaceXs, spaceSm, spaceMd, spaceLg, spaceXl, space2xl,
        radiusSm, radiusMd, radiusLg, radiusPill,
        borderThin, borderThick,
    ];

    // ------------------------------------------------------------------
    // Elevation
    // ------------------------------------------------------------------
    public static final elevationLow:Shadow =
        { distance: 1, angle: 90, color: shadowCast, alpha: 0.06, blur: 3 };
    public static final elevationMedium:Shadow =
        { distance: 2, angle: 90, color: shadowCast, alpha: 0.10, blur: 8 };
    public static final elevationHigh:Shadow =
        { distance: 4, angle: 90, color: shadowCast, alpha: 0.16, blur: 20 };

    // ------------------------------------------------------------------
    // Motion
    //
    // Durations are seconds, matching the HaxeUI `animation` shorthand.
    // ------------------------------------------------------------------
    /** A real role, not a placeholder: the `0s` animation delay is "no delay". **/
    public static final durationInstant:Float = 0;
    public static final durationFast:Float = 0.12;
    public static final durationNormal:Float = 0.2;
    public static final durationSlow:Float = 0.32;
    public static final easingStandard:String = "ease";

    /** Every animation duration the emitted sheet is allowed to express, in seconds. **/
    public static final durationTokens:Array<Float> = [
        durationInstant, durationFast, durationNormal, durationSlow,
    ];
}
