# design-system

Design tokens, theming, and the reusable component library — defined once in Haxe, rendered by both the html5 and OpenFL HaxeUI backends. This capability is the showcase's centerpiece.

## ADDED Requirements

### Requirement: Single-source design tokens
The design system SHALL define all visual primitives — semantic color roles with light and dark values, type scale, spacing scale, radii, elevation, and motion durations/easings — as data in one Haxe module, and the HaxeUI stylesheet consumed by both backends SHALL be generated from it with no hand-edited theme values.

HaxeUI resolves styles in `haxeui-core` and each backend applies the resolved `haxe.ui.styles.Style` to its own surface (`haxeui-html5` writes `element.style`; `haxeui-openfl` draws), so a single emitted stylesheet serves html5 and OpenFL. Emitting a per-backend theme would emit identical values twice, so the design system SHALL emit one sheet rather than one per target.

Values SHALL be emitted fully resolved rather than as HaxeUI `$vars`, because `haxe.ui.styles.Parser` substitutes vars textually at parse time — a var is baked into a rule when that rule parses, so re-pointing it later restyles nothing.

#### Scenario: Token change propagates to both targets
- **WHEN** the accent color token value is changed and the project is rebuilt
- **THEN** the web build and the iOS build both reflect the new value with no file other than the token module edited

#### Scenario: No orphan theme values
- **WHEN** the emitted stylesheet is inspected
- **THEN** every color, size, and duration in it traces to a named token, verified on two independent nets: suite oracles that scan the emitted sheet against the token lists, and a `make tokengate` grep over the design sources for raw literals outside the token module

### Requirement: Runtime light and dark theming
The design system SHALL support switching between light and dark themes at runtime without restart, SHALL default to the platform preference (`prefers-color-scheme` on web, trait collection on iOS), and SHALL persist a manual override in settings.

#### Scenario: Manual toggle
- **WHEN** the user toggles theme in Settings while a streamed answer is on screen
- **THEN** all visible components restyle to the other theme without losing scroll position or stream state

#### Scenario: Platform default
- **WHEN** the app starts with no stored override on a device set to dark appearance
- **THEN** the dark theme is active

### Requirement: Product component library
The design system SHALL provide the product components as stateless HaxeUI components (props in, events out, no domain state): Button (primary/ghost/danger), Chip, Card, ModeSelector, MessageInput, SourceCard and source grid, ProgressSteps, ThinkBox (collapsible), SuggestionChips, AnswerView, EmptyState, and Skeleton — each rendering correctly on both backends.

#### Scenario: Component reuse across targets
- **WHEN** the same view XML referencing library components is compiled for html5 and for OpenFL
- **THEN** both builds compile and render the components with layout and token styling intact

#### Scenario: MessageInput submit behavior
- **WHEN** the user presses Enter in MessageInput with non-empty text
- **THEN** a submit event fires with the text and the field clears; Shift+Enter inserts a newline instead

### Requirement: Streaming answer rendering
AnswerView SHALL render the markdown AST with tappable `[n]` citations and SHALL append streamed text into the live text surface without re-rendering the message subtree, with no visible flicker during patch application.

#### Scenario: Citation tap
- **WHEN** the user taps citation `[2]` in a rendered answer
- **THEN** source card 2 is highlighted and scrolled into view

#### Scenario: Flicker-free append
- **WHEN** 200 consecutive answer patches are applied to a mounted AnswerView
- **THEN** existing rendered nodes/objects are not destroyed and recreated (assertable via DOM node identity on web)

### Requirement: Living component gallery
The design system SHALL include a gallery build that renders every library component in every meaningful state, in both themes, compilable for both backends, serving as the visual review surface.

#### Scenario: Gallery as regression surface
- **WHEN** `make gallery` is built and opened
- **THEN** every component listed in the library requirement appears in both light and dark sections, including loading, error, and empty states
