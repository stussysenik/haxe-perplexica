# haxe-client-web

The browser build: HaxeUI html5 app consuming the live Phoenix backend.

## ADDED Requirements

### Requirement: Streaming chat search experience
The web app SHALL let an authenticated user submit a query with a chosen optimization mode (`speed|balanced|quality`), start a search via the `startSearch` mutation, subscribe to the session's SSE endpoint, and render research progress, sources, the streamed cited answer, think content, and follow-up suggestions live as events arrive, with follow-up questions carrying conversation history.

#### Scenario: End-to-end live search
- **WHEN** the user submits a query against the locally running Phoenix backend
- **THEN** progress feedback appears within 300 ms (optimistic pre-event state), source cards populate during research, the answer streams incrementally with citations, and the input re-enables on `message_end`

#### Scenario: Follow-up with history
- **WHEN** the user submits a second query in the same chat
- **THEN** the `startSearch` call includes the prior turns as history and the new message streams beneath the previous one

### Requirement: Streaming resilience
The web app SHALL detect a dropped `EventSource` connection, indicate the reconnecting state unobtrusively, and recover by restarting the search. The backend emits no `id:` lines and holds no replay buffer, so resume-in-place is not available; the client SHALL discard the partial answer on reconnect rather than splice an incomplete one.

#### Scenario: Mid-stream disconnect
- **WHEN** connectivity drops for 5 seconds during answer streaming and then recovers
- **THEN** a reconnecting indicator shows during the gap, the partial answer is cleared, the search restarts, and the completed answer is well-formed (streamed from scratch, not spliced)

### Requirement: Library management
The web app SHALL list persisted chats, open a chat with its full message history rendered from stored blocks, and support delete and archive via the existing GraphQL mutations.

#### Scenario: Reopen a past chat
- **WHEN** the user opens a chat from the library
- **THEN** all messages render from persisted blocks (answers, sources, citations) without starting any search session

### Requirement: Session authentication
The web app SHALL bootstrap by querying `/auth/whoami`; when unauthenticated it SHALL route the user through the backend's GitHub OAuth flow and return to the app, and it SHALL surface sign-out via the session-deletion endpoint. When the backend runs with `AUTH_BYPASS`, the app SHALL work with no auth interaction.

#### Scenario: Unauthenticated visit
- **WHEN** a signed-out user loads the app with OAuth enabled
- **THEN** they are taken through `/auth/github` and land back in the app signed in

### Requirement: Settings surface
The web app SHALL expose theme selection, optimization-mode default, and mode-config tuning (iterations/budget per mode via `updateModeConfig`/`resetModeConfig`), and SHALL display provider health from the `providers` query.

#### Scenario: Tune quality mode
- **WHEN** the user raises quality-mode max iterations and saves
- **THEN** the mutation succeeds and a subsequent quality search reflects the new cap in its emitted steps
