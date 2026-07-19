package perplexica.protocol;

import haxe.Json;

/**
 * Builders and decoders for the backend's GraphQL operations.
 *
 * Every operation is a pair: a `Request` builder and a decoder for the body it
 * comes back with. They are kept adjacent so a schema change touches one place.
 *
 * Tolerance is inherited from `Decode`: no response, however malformed, throws.
 * Anything that is not a GraphQL envelope lands on `Transport`, and anything
 * the server refused lands on `Refused` with the errors it gave.
 *
 * `Dynamic` appears only inside this module. Nothing it returns exposes it.
 *
 * ## Transport requirements
 *
 * POST to `/api/graphql` with `Content-Type: application/json`.
 *
 * **Do not follow redirects.** An unrecognised path on this backend answers 302
 * pointing at the Redwood dev server on another port, not 404 — a client with
 * redirects enabled will silently receive HTML from a different process and, if
 * it trusts the status code, try to parse it as a response. `Transport` catches
 * that here, but the cheaper fix is not to follow the redirect at all.
 */
class Gql {
    /**
     * A ready-to-send operation. `variables` is already-encoded JSON, so it
     * composes into the body by concatenation rather than a second encode.
     */
    public static function body(request:Api.Request):String {
        return '{"query":' + Json.stringify(request.query) + ',"variables":' + request.variables + '}';
    }

    // ── Search ──────────────────────────────────────────────────────────────

    static final CHAT_FIELDS = "id title createdAt bookmarkedAt archivedAt trashedAt purgesAt";

    /**
     * Starts the pipeline. The returned session id is the SSE topic — but note
     * the mutation *begins* the search, and events published before the client
     * subscribes are lost (the backend's PubSub has no replay buffer). Connect
     * the stream with as little as possible between the two calls.
     */
    public static function startSearch(query:String, chatId:String, messageId:String, mode:String,
                                       ?history:Array<{role:String, content:String}>):Api.Request {
        return {
            query: "mutation Start($q:String!,$c:String!,$m:String!,$o:String,$h:[HistoryEntry]){"
                 + "startSearch(query:$q,chatId:$c,messageId:$m,optimizationMode:$o,history:$h)"
                 + "{sessionId status}}",
            variables: Json.stringify({q: query, c: chatId, m: messageId, o: mode, h: history ?? []})
        };
    }

    public static function searchStarted(body:String):Api.Reply<Api.SearchStart> {
        return envelope(body, "startSearch", raw -> {
            final id = Decode.str(raw.sessionId);
            id == null ? null : {sessionId: id, status: Decode.str(raw.status) ?? ""};
        });
    }

    // ── Library queries ─────────────────────────────────────────────────────
    // Four chat lists that back the Library tabs. `chats` is the default tab and
    // already excludes archived and trashed rows server-side, so the client
    // never filters it itself.

    public static function chats():Api.Request return list("chats");
    public static function bookmarkedChats():Api.Request return list("bookmarkedChats");
    public static function archivedChats():Api.Request return list("archivedChats");
    public static function trashedChats():Api.Request return list("trashedChats");

    static function list(field:String):Api.Request {
        return {query: '{$field{$CHAT_FIELDS}}', variables: "{}"};
    }

    /** Decodes any of the four list queries; pass the field the request asked for. */
    public static function chatList(body:String, field:String):Api.Reply<Array<Api.Chat>> {
        return envelope(body, field, raw -> collect(raw, chatValue));
    }

    public static function chat(id:String):Api.Request {
        return {
            query: 'query Chat($$id:ID!){chat(id:$$id){$CHAT_FIELDS}}',
            variables: Json.stringify({id: id})
        };
    }

    public static function singleChat(body:String):Api.Reply<Api.Chat> {
        return envelope(body, "chat", chatValue);
    }

    public static function messages(chatId:String):Api.Request {
        return {
            query: "query Messages($c:ID!){messages(chatId:$c)"
                 + "{id messageId chatId query status createdAt responseBlocks}}",
            variables: Json.stringify({c: chatId})
        };
    }

    public static function messageList(body:String):Api.Reply<Array<Api.Message>> {
        return envelope(body, "messages", raw -> collect(raw, message));
    }

    // ── Chat lifecycle ──────────────────────────────────────────────────────
    // All five state transitions return the updated chat, so the caller can
    // replace its row from the response instead of re-fetching the list.
    //
    // `trashChat` is the user-facing delete: a soft delete with a 30-day grace
    // window. `purgeChat` and `deleteChat` are irreversible and return only a
    // success flag — `purgeChat` is the Trash tab's confirm action, and
    // `deleteChat` is the older unconditional delete that bypasses the grace
    // window entirely. Neither should be wired to a plain "Delete" button.

    public static function toggleChatBookmark(id:String):Api.Request return transition("toggleChatBookmark", id);
    public static function archiveChat(id:String):Api.Request return transition("archiveChat", id);
    public static function trashChat(id:String):Api.Request return transition("trashChat", id);

    /** Clears both the archived and trashed timestamps in one call. */
    public static function restoreChat(id:String):Api.Request return transition("restoreChat", id);

    static function transition(field:String, id:String):Api.Request {
        return {
            query: 'mutation M($$id:ID!){$field(id:$$id){$CHAT_FIELDS}}',
            variables: Json.stringify({id: id})
        };
    }

    /** Decodes any lifecycle mutation; pass the field the request asked for. */
    public static function chatChanged(body:String, field:String):Api.Reply<Api.Chat> {
        return envelope(body, field, chatValue);
    }

    public static function purgeChat(id:String):Api.Request return destroy("purgeChat", id);
    public static function deleteChat(id:String):Api.Request return destroy("deleteChat", id);

    static function destroy(field:String, id:String):Api.Request {
        return {
            query: 'mutation D($$id:ID!){$field(id:$$id){success}}',
            variables: Json.stringify({id: id})
        };
    }

    public static function destroyed(body:String, field:String):Api.Reply<Bool> {
        return envelope(body, field, raw -> Std.isOfType(raw.success, Bool) ? (raw.success : Bool) : null);
    }

    // ── Mode config ─────────────────────────────────────────────────────────

    static final MODE_FIELDS = "mode maxIterations budgetMs measuredEtaMs";

    public static function modeConfigs():Api.Request {
        return {query: '{modeConfigs{$MODE_FIELDS}}', variables: "{}"};
    }

    public static function modeConfigList(body:String):Api.Reply<Array<Api.ModeConfig>> {
        return envelope(body, "modeConfigs", raw -> collect(raw, modeConfig));
    }

    public static function updateModeConfig(mode:String, maxIterations:Int, budgetMs:Int):Api.Request {
        return {
            query: "mutation U($m:String!,$i:Int!,$b:Int!){"
                 + 'updateModeConfig(mode:$$m,maxIterations:$$i,budgetMs:$$b){$MODE_FIELDS}}',
            variables: Json.stringify({m: mode, i: maxIterations, b: budgetMs})
        };
    }

    /** Restores the mode's *seed* defaults, which need not equal what was live. */
    public static function resetModeConfig(mode:String):Api.Request {
        return {
            query: 'mutation R($$m:String!){resetModeConfig(mode:$$m){$MODE_FIELDS}}',
            variables: Json.stringify({m: mode})
        };
    }

    public static function modeConfigChanged(body:String, field:String):Api.Reply<Api.ModeConfig> {
        return envelope(body, field, modeConfig);
    }

    // ── Providers ───────────────────────────────────────────────────────────

    public static function providers():Api.Request {
        return {
            query: "{providers{key health chatModels{key name} embeddingModels{key name}}}",
            variables: "{}"
        };
    }

    public static function providerList(body:String):Api.Reply<Array<Api.Provider>> {
        return envelope(body, "providers", raw -> collect(raw, provider));
    }

    // ── Envelope ────────────────────────────────────────────────────────────

    /**
     * Unwraps one response.
     *
     * The ordering here is the whole point. `data` and `errors` are not
     * exclusive — a resolver failure returns *both*, with the requested field
     * nulled and an error explaining it. So presence of `errors` cannot decide
     * the outcome; only whether the field itself decoded can. A response that
     * carries a usable value alongside warnings is still `Ok`.
     */
    static function envelope<T>(body:String, field:String, decode:Dynamic->Null<T>):Api.Reply<T> {
        final root:Dynamic = try Json.parse(body) catch (_) return Transport("response was not JSON");
        if (root == null || !Reflect.isObject(root)) return Transport("response was not a JSON object");

        final errors = errorList(Reflect.field(root, "errors"));
        final data:Dynamic = Reflect.field(root, "data");

        // No `data` key at all: the document failed validation and never ran.
        if (data == null || !Reflect.isObject(data)) return Refused(orElse(errors, "response carried neither data nor errors"));

        final raw:Dynamic = Reflect.field(data, field);
        if (raw == null) return Refused(orElse(errors, 'response had no "$field" field'));

        final value = decode(raw);
        return value == null
            ? Refused(orElse(errors, 'could not decode "$field"'))
            : Ok(value);
    }

    /** Guarantees `Refused` is never empty, so callers always have something to show. */
    static function orElse(errors:Array<Api.GqlError>, fallback:String):Array<Api.GqlError> {
        if (errors.length > 0) return errors;
        return [{message: fallback, path: [], code: null, fields: []}];
    }

    static function errorList(raw:Dynamic):Array<Api.GqlError> {
        final out = [];
        for (item in Decode.array(raw)) {
            if (item == null) continue;
            final extensions:Dynamic = Reflect.field(item, "extensions");
            out.push({
                message: Decode.str(item.message) ?? "unspecified error",
                path: Decode.strings(item.path),
                code: extensions == null ? null : Decode.str(extensions.code),
                fields: extensions == null ? [] : fieldProblems(Reflect.field(extensions, "fields"))
            });
        }
        return out;
    }

    /** `extensions.fields` is an object keyed by input field name, not a list. */
    static function fieldProblems(raw:Dynamic):Array<{field:String, problem:String}> {
        if (raw == null || !Reflect.isObject(raw)) return [];
        final out = [];
        for (name in Reflect.fields(raw)) {
            out.push({field: name, problem: Decode.str(Reflect.field(raw, name)) ?? ""});
        }
        return out;
    }

    // ── Value decoders ──────────────────────────────────────────────────────

    /** Drops entries that fail to decode rather than failing the whole list. */
    static function collect<T>(raw:Dynamic, decode:Dynamic->Null<T>):Null<Array<T>> {
        if (!Std.isOfType(raw, Array)) return null;
        final out = [];
        for (item in Decode.array(raw)) {
            final value = decode(item);
            if (value != null) out.push(value);
        }
        return out;
    }

    static function chatValue(raw:Dynamic):Null<Api.Chat> {
        if (raw == null) return null;
        final id = Decode.str(raw.id);
        if (id == null) return null;
        return {
            id: id,
            title: Decode.str(raw.title) ?? "",
            createdAt: Decode.str(raw.createdAt),
            bookmarkedAt: Decode.str(raw.bookmarkedAt),
            archivedAt: Decode.str(raw.archivedAt),
            trashedAt: Decode.str(raw.trashedAt),
            purgesAt: Decode.str(raw.purgesAt)
        };
    }

    static function message(raw:Dynamic):Null<Api.Message> {
        if (raw == null) return null;
        final id = Decode.str(raw.id);
        if (id == null) return null;

        // Stored blocks use the same shape the SSE stream emits, so they go
        // through the same decoder — the library renders exactly what streamed.
        final blocks = [];
        for (item in Decode.array(raw.responseBlocks)) {
            final block = Decode.block(item);
            if (block != null) blocks.push(block);
        }

        return {
            id: id,
            messageId: Decode.str(raw.messageId) ?? "",
            chatId: Decode.str(raw.chatId) ?? "",
            query: Decode.str(raw.query) ?? "",
            status: Decode.str(raw.status) ?? "",
            createdAt: Decode.str(raw.createdAt),
            blocks: blocks
        };
    }

    static function modeConfig(raw:Dynamic):Null<Api.ModeConfig> {
        if (raw == null) return null;
        final mode = Decode.str(raw.mode);
        final maxIterations = int(raw.maxIterations);
        final budgetMs = int(raw.budgetMs);
        if (mode == null || maxIterations == null || budgetMs == null) return null;
        return {mode: mode, maxIterations: maxIterations, budgetMs: budgetMs, measuredEtaMs: int(raw.measuredEtaMs)};
    }

    static function provider(raw:Dynamic):Null<Api.Provider> {
        if (raw == null) return null;
        final key = Decode.str(raw.key);
        if (key == null) return null;
        return {
            key: key,
            health: health(Decode.str(raw.health)),
            chatModels: collect(raw.chatModels, modelInfo) ?? [],
            embeddingModels: collect(raw.embeddingModels, modelInfo) ?? []
        };
    }

    static function health(raw:Null<String>):Api.ProviderHealth {
        return switch raw {
            case "healthy": Healthy;
            case "degraded": Degraded;
            case "down": Down;
            case other: UnknownHealth(other ?? "");
        }
    }

    static function modelInfo(raw:Dynamic):Null<Api.ModelInfo> {
        if (raw == null) return null;
        final key = Decode.str(raw.key);
        if (key == null) return null;
        return {key: key, name: Decode.str(raw.name) ?? key};
    }

    /** JSON has one number type; a whole float is still a valid integer here. */
    static function int(raw:Dynamic):Null<Int> {
        if (Std.isOfType(raw, Int)) return (raw : Int);
        if (Std.isOfType(raw, Float)) {
            final f:Float = raw;
            return f == Math.ffloor(f) ? Std.int(f) : null;
        }
        return null;
    }
}
