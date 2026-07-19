package perplexica.test;

/**
 * Reads recorded transcripts from `test/fixtures/`.
 *
 * The event splitting here is deliberately naive — blank-line separated, which
 * is all the recorded files need. The real incremental parser (chunk splits,
 * CRLF, keepalives) is task 2.3 and gets its own suite; using it here would
 * make the decoder tests depend on a component they are meant to be
 * independent of.
 */
class Fixtures {
    public static final names = [
        "speed-basic",
        "quality-think",
        "balanced-cited",
        "error-upstream-failure"
    ];

    public static function raw(name:String):String {
        return sys.io.File.getContent('test/fixtures/$name.sse');
    }

    /** The recorded response body for a GraphQL operation, byte for byte. */
    public static function graphql(name:String):String {
        return sys.io.File.getContent('test/fixtures/graphql/$name.response.json');
    }

    /** Splits a transcript into `(eventName, dataPayload)` pairs, dropping keepalive comments. */
    public static function events(name:String):Array<{name:String, data:String}> {
        final out = [];
        for (chunk in StringTools.replace(raw(name), "\r\n", "\n").split("\n\n")) {
            var eventName = null;
            final dataLines = [];
            for (line in chunk.split("\n")) {
                if (StringTools.startsWith(line, "event: ")) eventName = line.substr(7);
                else if (StringTools.startsWith(line, "data: ")) dataLines.push(line.substr(6));
            }
            if (eventName != null) out.push({name: eventName, data: dataLines.join("\n")});
        }
        return out;
    }
}
