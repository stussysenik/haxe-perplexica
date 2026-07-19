package perplexica.protocol;

import haxe.Json;

/**
 * Decodes SSE payloads into `Wire` types.
 *
 * Tolerance is the governing rule: no input, however malformed, may throw.
 * A stream that hits one unrecognised event must keep delivering the rest, so
 * every failure path lands on an `Unknown*` variant instead of an exception.
 *
 * `Dynamic` appears only inside this module. Nothing it returns exposes it.
 */
// `Gql` decodes the same block shape out of a message's stored `responseBlocks`,
// and reuses the primitive coercions below rather than growing a second copy.
@:allow(perplexica.protocol.Gql)
class Decode {
    /**
     * Decodes one event given the name from the SSE `event:` line and the
     * joined `data:` payload. The name selects the variant — the payload's own
     * `type` field is redundant, and `connected` does not carry one at all.
     */
    public static function event(name:String, payload:String):Wire.SearchEvent {
        final json:Dynamic = try Json.parse(payload) catch (_) return UnknownEvent(name);
        if (json == null) return UnknownEvent(name);

        return switch name {
            case "connected":
                final id = str(json.session_id);
                id == null ? UnknownEvent(name) : Connected(id);

            case "block":
                final b = block(json.block);
                b == null ? UnknownEvent(name) : BlockAdded(b);

            case "update_block":
                // snake_case on the wire, despite the backend moduledoc's `blockId`.
                final id = str(json.block_id);
                id == null ? UnknownEvent(name) : BlockUpdated(id, array(json.patch).map(patchOp));

            case "research_complete": ResearchComplete;
            case "message_end": MessageEnd;

            // The reason travels in `data`; fall back rather than lose the failure.
            case "error": Failed(str(json.data) ?? "unknown error");

            case other: UnknownEvent(other);
        }
    }

    static function block(raw:Dynamic):Null<Wire.Block> {
        if (raw == null) return null;
        final id = str(raw.id);
        final kind = str(raw.type);
        if (id == null || kind == null) return null;

        return switch kind {
            case "research": Research(id, array(raw.subSteps).map(subStep));
            case "source": Sources(id, sources(raw.data));
            case "text": Text(id, str(raw.data) ?? "");
            case "suggestion": Suggestions(id, strings(raw.data));
            case other: UnknownBlock(id, other);
        }
    }

    static function subStep(raw:Dynamic):Wire.SubStep {
        if (raw == null) return UnknownSubStep("");
        return switch str(raw.type) {
            case "searching": Searching(strings(raw.data));
            case "searchResults": SearchResults(sources(raw.data));
            case "reasoning": Reasoning(str(raw.data) ?? "");
            case other: UnknownSubStep(other ?? "");
        }
    }

    static function patchOp(raw:Dynamic):Wire.PatchOp {
        if (raw == null) return UnsupportedOp("", "");
        final op = str(raw.op) ?? "";
        final path = str(raw.path) ?? "";
        // Only whole-value replaces are modelled; the backend emits no deltas.
        if (op != "replace") return UnsupportedOp(op, path);

        return switch path {
            case "/subSteps": ReplaceSubSteps(array(raw.value).map(subStep));
            case "/data":
                final text = str(raw.value);
                text == null ? UnsupportedOp(op, path) : ReplaceText(text);
            case other: UnsupportedOp(op, other);
        }
    }

    /** Flattens the wire's `{metadata:{title,url}, content}` nesting. */
    static function sources(raw:Dynamic):Array<Wire.Source> {
        final out = [];
        for (item in array(raw)) {
            if (item == null) continue;
            final metadata:Dynamic = item.metadata;
            if (metadata == null) continue;
            final url = str(metadata.url);
            if (url == null) continue;
            out.push({title: str(metadata.title) ?? "", url: url, content: str(item.content) ?? ""});
        }
        return out;
    }

    static function strings(raw:Dynamic):Array<String> {
        final out = [];
        for (item in array(raw)) {
            final s = str(item);
            if (s != null) out.push(s);
        }
        return out;
    }

    static function array(raw:Dynamic):Array<Dynamic> {
        return Std.isOfType(raw, Array) ? (raw : Array<Dynamic>) : [];
    }

    static function str(raw:Dynamic):Null<String> {
        return Std.isOfType(raw, String) ? (raw : String) : null;
    }
}
