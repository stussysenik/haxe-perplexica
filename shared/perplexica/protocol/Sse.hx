package perplexica.protocol;

import haxe.io.Bytes;
import haxe.io.BytesBuffer;

/** One dispatched SSE event. `id` is the stream's last seen id, which persists across events. */
typedef SseEvent = {
    var id:String;
    var name:String;
    var data:String;
}

/**
 * Incremental SSE parser (WHATWG event-stream rules) over arbitrary byte chunks.
 *
 * The byte source is the target's problem: the web build gets framing from
 * `EventSource`, the iOS build hands cURL write-callback buffers straight to
 * `feed`. Nothing here knows which. Chunk boundaries are arbitrary and may
 * land anywhere — mid-line, mid-CRLF, or mid-UTF-8-codepoint — so both the
 * undecodable byte tail and the unterminated line tail are carried forward
 * rather than guessed at.
 */
class Sse {
    /** Last `id:` seen, per the spec's persistence rule: it outlives the event that carried it. */
    public var lastEventId(default, null):String = "";

    /** Last `retry:` seen, in milliseconds; `null` until the server sends one. */
    public var retryMs(default, null):Null<Int> = null;

    /** Bytes that cannot yet be decoded: a UTF-8 sequence cut by the chunk boundary. */
    var carry:Bytes = Bytes.alloc(0);

    /** Text after the last complete line terminator, including a `\r` that may still become `\r\n`. */
    var pending:String = "";

    var eventName:String = "message";
    var data:Array<String> = [];

    public function new() {}

    /** Consumes one chunk and returns the events it completed — often none. */
    public function feed(chunk:Bytes):Array<SseEvent> {
        var buffer = chunk;
        if (carry.length > 0) {
            final joined = new BytesBuffer();
            joined.add(carry);
            joined.add(chunk);
            buffer = joined.getBytes();
        }

        final decodable = decodableLength(buffer);
        carry = buffer.sub(decodable, buffer.length - decodable);
        return consume(buffer.getString(0, decodable, UTF8));
    }

    /**
     * Length of the prefix of `bytes` that is whole UTF-8.
     *
     * Only the final sequence can be cut, and it is at most four bytes long,
     * so this looks back three bytes at most.
     */
    static function decodableLength(bytes:Bytes):Int {
        final length = bytes.length;
        var i = length - 1;
        while (i >= 0 && i > length - 4) {
            final byte = bytes.get(i);
            if ((byte & 0x80) == 0) return length;
            if ((byte & 0xC0) != 0x80) {
                final needed = if ((byte & 0xE0) == 0xC0) 2
                    else if ((byte & 0xF0) == 0xE0) 3
                    else if ((byte & 0xF8) == 0xF0) 4
                    else 1; // malformed lead; let the decoder deal with it
                return length - i < needed ? i : length;
            }
            i--;
        }
        return length;
    }

    function consume(text:String):Array<SseEvent> {
        pending += text;

        final out = [];
        var start = 0;
        while (true) {
            final at = endOfLine(pending, start);
            if (at == -1) break;

            // A trailing `\r` is ambiguous until the next chunk says whether an
            // `\n` follows. Treating it as a terminator now would split one
            // line ending into two and dispatch a phantom empty line.
            if (pending.charCodeAt(at) == 13 && at == pending.length - 1) break;

            final line = pending.substring(start, at);
            start = at + (pending.charCodeAt(at) == 13 && pending.charCodeAt(at + 1) == 10 ? 2 : 1);

            final event = accept(line);
            if (event != null) out.push(event);
        }

        pending = pending.substring(start);
        return out;
    }

    static function endOfLine(text:String, from:Int):Int {
        var i = from;
        while (i < text.length) {
            final code = text.charCodeAt(i);
            if (code == 10 || code == 13) return i;
            i++;
        }
        return -1;
    }

    /** Applies one line, returning an event if that line closed a block. */
    function accept(line:String):Null<SseEvent> {
        if (line == "") return dispatch();
        if (line.charCodeAt(0) == ":".code) return null; // keepalive comment

        final colon = line.indexOf(":");
        final field = colon == -1 ? line : line.substring(0, colon);
        var value = colon == -1 ? "" : line.substring(colon + 1);
        if (value.charCodeAt(0) == " ".code) value = value.substr(1);

        switch field {
            case "event": eventName = value;
            case "data": data.push(value);
            case "id": lastEventId = value;
            case "retry": if (isDigits(value)) retryMs = Std.parseInt(value);
            default: // unknown fields are ignored, not errors
        }
        return null;
    }

    function dispatch():Null<SseEvent> {
        if (data.length == 0) {
            eventName = "message"; // a data-less block still resets the name
            return null;
        }

        final event = {id: lastEventId, name: eventName, data: data.join("\n")};
        eventName = "message";
        data = [];
        return event;
    }

    static function isDigits(value:String):Bool {
        if (value.length == 0) return false;
        for (i in 0...value.length) {
            final code = value.charCodeAt(i);
            if (code < "0".code || code > "9".code) return false;
        }
        return true;
    }
}
