# haxe-client-ios

The native iOS build: the same HaxeUI views compiled via OpenFL/Lime and hxcpp into an iOS app.

## ADDED Requirements

### Requirement: Shared views compiled natively
The iOS app SHALL be produced from the same view XML, code-behind, store, and design-system components as the web build, with per-target code confined to transport byte sources, platform integration (theme trait, cookies, auth session), and the app entry point.

#### Scenario: Feature parity build
- **WHEN** the iOS target is built after a feature lands in the shared views
- **THEN** the feature is present on iOS with no view-layer code duplicated per target (verified by target-conditional audit of `client/` sources)

### Requirement: Native SSE streaming
The iOS app SHALL stream search events over the backend's SSE endpoint using a native byte source (Lime cURL write-callbacks, or an NSURLSession extern behind the same byte-stream interface) feeding the shared SSE parser, SHALL deliver events on the UI thread, and SHALL recover from a dropped stream by restarting the search using exponential backoff from 1 s to 30 s. The backend emits no `id:` lines and holds no replay buffer, so resume-in-place is not available.

#### Scenario: Live search on simulator
- **WHEN** a query is submitted from the iOS simulator against the locally running backend
- **THEN** progress, sources, and the cited answer stream into the UI to completion, visually consistent with the web build

#### Scenario: Backgrounding during stream
- **WHEN** the app is backgrounded mid-stream and foregrounded
- **THEN** the client reports the interrupted stream, restarts the search, and the answer completes without duplication or spliced partial content

### Requirement: iOS authentication modes
The iOS app SHALL operate with zero auth interaction against a backend running `AUTH_BYPASS`, and SHALL support the GitHub OAuth flow via an in-app web authentication session whose resulting backend session cookie is applied to all subsequent HTTP and SSE requests.

#### Scenario: Dev demo path
- **WHEN** the backend runs with `AUTH_BYPASS` set
- **THEN** the iOS app reaches the chat experience directly with no sign-in UI

#### Scenario: OAuth sign-in
- **WHEN** the user completes GitHub sign-in in the in-app auth session
- **THEN** `/auth/whoami` succeeds over both the HTTP client and the SSE connection using the shared session cookie

### Requirement: Platform-conformant presentation
The iOS app SHALL respect safe areas, the on-screen keyboard (input stays visible while composing), system dark/light appearance as the default theme, and touch conventions (scroll momentum, tap targets ≥ 44 pt) across iPhone screen sizes.

#### Scenario: Compose with keyboard open
- **WHEN** the user focuses MessageInput on an iPhone-sized viewport
- **THEN** the input remains visible above the keyboard and the message list stays scrollable

#### Scenario: Appearance change
- **WHEN** the system switches to dark appearance while the app is open and no manual override is set
- **THEN** the app transitions to the dark theme
