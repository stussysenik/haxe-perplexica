package perplexica.test;

import haxe.Json;
import perplexica.protocol.Api;
import perplexica.protocol.Gql;
import utest.Assert;
import utest.Test;

/**
 * GraphQL suite, run against the pairs recorded in `test/fixtures/graphql/`.
 *
 * The error fixtures are the reason this suite exists. Four distinct failure
 * shapes come back from one endpoint, three of them carrying an `errors` array
 * that means something different each time, and one of them carrying a usable
 * `data` key alongside it. A decoder that treats "has errors" as "failed" gets
 * three of the four wrong.
 */
class TestGql extends Test {
    // ── Success shapes ──────────────────────────────────────────────────────

    function testProvidersDecodeWithNestedModelLists() {
        switch Gql.providerList(Fixtures.graphql("providers")) {
            case Ok(providers):
                Assert.equals(3, providers.length);
                Assert.same(["cerebras", "glm", "nim"], providers.map(p -> p.key));

                // The capture happened to land mid-degrade: the registry's 60s
                // health check had just demoted glm. Unplanned, and the more
                // valuable for it — `degraded` is a shape the backend really
                // produces, not one inferred from reading the registry source.
                Assert.same([Healthy, Degraded, Healthy], providers.map(p -> p.health));

                // A degraded provider still advertises its models; health gates
                // routing, not the catalogue. A client that hides models from
                // unhealthy providers would empty the picker on a transient blip.
                for (p in providers) Assert.isTrue(p.chatModels.length > 0);

                // Only one recorded provider serves embeddings — the decoder must
                // not confuse "absent list" with "failed to decode".
                final withEmbeddings = providers.filter(p -> p.embeddingModels.length > 0);
                Assert.equals(1, withEmbeddings.length);
                Assert.equals("nim", withEmbeddings[0].key);
            case other: Assert.fail('expected Ok, got $other');
        }
    }

    function testModeConfigsDecodeWithNullMeasuredEta() {
        switch Gql.modeConfigList(Fixtures.graphql("mode-configs")) {
            case Ok(configs):
                Assert.same(["speed", "balanced", "quality"], configs.map(c -> c.mode));
                // Null in every recorded run: the backend has not observed enough
                // timing samples, so the client always needs a static fallback.
                for (c in configs) Assert.isNull(c.measuredEtaMs);
                final speed = configs[0];
                Assert.equals(2, speed.maxIterations);
                Assert.equals(7000, speed.budgetMs);
            case other: Assert.fail('expected Ok, got $other');
        }
    }

    function testStartSearchDecodesTheRecordedMutationResponse() {
        // Recorded by capture.sh for task 1.2, before this module existed —
        // an independently produced fixture, not one this suite's code shaped.
        final body = sys.io.File.getContent("test/fixtures/speed-basic.response.json");
        switch Gql.searchStarted(body) {
            case Ok(start):
                Assert.equals("7a3f653d-3bdd-482a-a508-1f59dd3d7cca", start.sessionId);
                Assert.equals("started", start.status);
            case other: Assert.fail('expected Ok, got $other');
        }
    }

    function testStoredMessageBlocksDecodeThroughTheSseDecoder() {
        switch Gql.messageList(Fixtures.graphql("messages")) {
            case Ok(messages):
                Assert.equals(1, messages.length);
                final m = messages[0];
                Assert.equals("completed", m.status);
                Assert.isTrue(m.query.length > 0);

                // Persistence keeps the source and text blocks and drops the
                // research block — the library renders an answer, not a replay.
                Assert.equals(2, m.blocks.length);
                switch m.blocks[0] {
                    case Sources(_, sources): Assert.isTrue(sources.length > 0);
                    case other: Assert.fail('expected Sources, got $other');
                }
                switch m.blocks[1] {
                    case Text(_, text): Assert.isTrue(text.length > 0);
                    case other: Assert.fail('expected Text, got $other');
                }
            case other: Assert.fail('expected Ok, got $other');
        }
    }

    function testPurgeReturnsABareSuccessFlag() {
        switch Gql.destroyed(Fixtures.graphql("lifecycle-purge"), "purgeChat") {
            case Ok(success): Assert.isTrue(success);
            case other: Assert.fail('expected Ok, got $other');
        }
    }

    // ── Lifecycle ───────────────────────────────────────────────────────────

    function testTrashSetsBothTrashedAtAndTheDerivedPurgesAt() {
        final chat = okChat("lifecycle-trash", "trashChat");
        Assert.notNull(chat.trashedAt);
        Assert.notNull(chat.purgesAt);
        Assert.isNull(chat.archivedAt);

        // purgesAt is derived server-side as trashedAt + 30 days. Pinning the
        // relationship catches a backend that changes the grace window without
        // the client noticing it now shows the wrong countdown.
        Assert.equals("2026-07-18 23:49:03.423776Z", chat.trashedAt);
        Assert.equals("2026-08-17 23:49:03.423776Z", chat.purgesAt);
    }

    function testRestoreClearsArchivedAndTrashedTogether() {
        final chat = okChat("lifecycle-restore-trash", "restoreChat");
        Assert.isNull(chat.trashedAt);
        Assert.isNull(chat.archivedAt);
        // purgesAt is derived from trashedAt, so clearing one must clear both.
        Assert.isNull(chat.purgesAt);
    }

    function testBookmarkIsIndependentOfTheOtherLifecycleStates() {
        final on = okChat("lifecycle-bookmark-on", "toggleChatBookmark");
        Assert.notNull(on.bookmarkedAt);
        Assert.isNull(on.archivedAt);
        Assert.isNull(on.trashedAt);

        final off = okChat("lifecycle-bookmark-off", "toggleChatBookmark");
        Assert.isNull(off.bookmarkedAt);
    }

    function testTrashedListCarriesTheSamePurgeCountdownAsTheMutation() {
        // The list query and the mutation derive purgesAt independently
        // server-side; if they ever disagree the Trash tab shows one countdown
        // and the row it came from shows another.
        final fromMutation = okChat("lifecycle-trash", "trashChat");
        switch Gql.chatList(Fixtures.graphql("trashed-chats"), "trashedChats") {
            case Ok(chats):
                Assert.equals(1, chats.length);
                Assert.equals(fromMutation.id, chats[0].id);
                Assert.equals(fromMutation.purgesAt, chats[0].purgesAt);
            case other: Assert.fail('expected Ok, got $other');
        }
    }

    function testTimestampsKeepTheServersSpaceSeparatedFormat() {
        // Not ISO-8601: a space where the T belongs. Kept verbatim rather than
        // normalised, so a caller that reaches for a date parser is forced to
        // confront the format instead of silently getting an invalid date.
        final chat = okChat("lifecycle-trash", "trashChat");
        Assert.isTrue(chat.trashedAt.indexOf(" ") > 0, "expected a space separator");
        Assert.isTrue(chat.trashedAt.indexOf("T") < 0, "expected no ISO-8601 T");
    }

    // ── Error shapes ────────────────────────────────────────────────────────

    function testValidationErrorHasNoDataKeyAndNoPath() {
        switch Gql.chatList(Fixtures.graphql("error-unknown-field"), "chats") {
            case Refused(errors):
                Assert.equals(1, errors.length);
                // Never reached a resolver, so nothing to attribute it to.
                Assert.equals(0, errors[0].path.length);
                Assert.isNull(errors[0].code);
                Assert.isTrue(errors[0].message.indexOf("Cannot query field") == 0);
            case other: Assert.fail('expected Refused, got $other');
        }
    }

    function testOneBadVariableCanYieldSeveralErrors() {
        switch Gql.singleChat(Fixtures.graphql("error-bad-variable-type")) {
            case Refused(errors):
                // Absinthe reports the argument and the variable separately;
                // a UI that renders only errors[0] loses the useful half.
                Assert.equals(2, errors.length);
                for (e in errors) Assert.equals(0, e.path.length);
            case other: Assert.fail('expected Refused, got $other');
        }
    }

    function testResolverErrorArrivesAlongsideANullDataField() {
        // This is the shape that breaks naive decoders: `data` is present and
        // well-formed, the requested field is simply null, and the reason is in
        // `errors`. Presence of `data` cannot mean success.
        final body = Fixtures.graphql("error-missing-chat");
        Assert.isTrue(body.indexOf('"data"') >= 0, "fixture should carry a data key");

        switch Gql.singleChat(body) {
            case Refused(errors):
                Assert.equals(1, errors.length);
                Assert.equals("Chat not found", errors[0].message);
                Assert.same(["chat"], errors[0].path);
                Assert.isNull(errors[0].code);
            case other: Assert.fail('expected Refused, got $other');
        }
    }

    function testDomainErrorExposesMachineReadableExtensions() {
        switch Gql.modeConfigChanged(Fixtures.graphql("error-bad-mode"), "resetModeConfig") {
            case Refused(errors):
                final e = errors[0];
                // The message degrades to a bare "validation failed" — all the
                // actionable detail is in extensions, which is why the decoder
                // lifts it rather than leaving callers to branch on prose.
                Assert.equals("validation failed", e.message);
                Assert.equals("validation_failed", e.code);
                Assert.same(["resetModeConfig"], e.path);
                Assert.equals(1, e.fields.length);
                Assert.equals("mode", e.fields[0].field);
                Assert.isTrue(e.fields[0].problem.indexOf("not-a-real-mode") > 0);
            case other: Assert.fail('expected Refused, got $other');
        }
    }

    function testHtmlRedirectBodyIsATransportFailureNotAGraphqlOne() {
        // An unknown path answers 302 toward the Redwood dev server, so a client
        // that follows redirects lands on HTML from another process. It must not
        // read as a GraphQL rejection — there is nothing to show the user and
        // nothing to fix in the request.
        final html = sys.io.File.getContent("test/fixtures/graphql/error-transport-404.response.txt");
        switch Gql.chatList(html, "chats") {
            case Transport(_): Assert.pass();
            case other: Assert.fail('expected Transport, got $other');
        }
    }

    function testDecodableFieldAlongsideErrorsIsStillOk() {
        // The converse of the resolver-error case, and the reason the envelope
        // decides on the field rather than on the errors array. No recorded
        // fixture produces this, so it is constructed: a partial success with a
        // warning attached must not be thrown away.
        final body = '{"data":{"chats":[{"id":"a","title":"kept"}]},'
                   + '"errors":[{"message":"deprecated field","path":["chats"]}]}';
        switch Gql.chatList(body, "chats") {
            case Ok(chats):
                Assert.equals(1, chats.length);
                Assert.equals("kept", chats[0].title);
            case other: Assert.fail('expected Ok, got $other');
        }
    }

    function testRejectedAlwaysCarriesAtLeastOneError() {
        // A server that nulls a field without explaining itself still has to
        // produce something the UI can render.
        switch Gql.singleChat('{"data":{"chat":null}}') {
            case Refused(errors): Assert.equals(1, errors.length);
            case other: Assert.fail('expected Refused, got $other');
        }
    }

    // ── Tolerance ───────────────────────────────────────────────────────────

    function testNoInputThrows() {
        final hostile = [
            "", "   ", "null", "[]", "0", '"a string"', "{", '{"data":',
            '{"data":null}', '{"data":{}}', '{"errors":[]}', '{"errors":[null]}',
            '{"errors":"not an array"}', '{"data":{"chats":"not a list"}}',
            '{"data":{"chats":[null,{},{"id":1}]}}',
            "<html><body>redirected</body></html>", " "
        ];
        for (body in hostile) {
            // Every public decoder, so a new one cannot quietly skip the net.
            Gql.chatList(body, "chats");
            Gql.singleChat(body);
            Gql.messageList(body);
            Gql.providerList(body);
            Gql.modeConfigList(body);
            Gql.modeConfigChanged(body, "updateModeConfig");
            Gql.chatChanged(body, "archiveChat");
            Gql.destroyed(body, "purgeChat");
            Gql.searchStarted(body);
        }
        Assert.pass();
    }

    function testMalformedListEntriesAreDroppedNotFatal() {
        // One bad row in a library list must not blank the whole tab.
        switch Gql.chatList('{"data":{"chats":[{"id":"a","title":"kept"},null,{"title":"no id"}]}}', "chats") {
            case Ok(chats):
                Assert.equals(1, chats.length);
                Assert.equals("a", chats[0].id);
            case other: Assert.fail('expected Ok, got $other');
        }
    }

    function testUnknownProviderHealthIsCarriedNotDropped() {
        final body = '{"data":{"providers":[{"key":"k","health":"quarantined","chatModels":[],"embeddingModels":[]}]}}';
        switch Gql.providerList(body) {
            case Ok(providers): Assert.same(UnknownHealth("quarantined"), providers[0].health);
            case other: Assert.fail('expected Ok, got $other');
        }
    }

    function testWholeFloatsDecodeAsIntegers() {
        // JSON has one number type; a backend that serialises 7000 as 7000.0
        // must not blank the whole mode config.
        final body = '{"data":{"modeConfigs":[{"mode":"speed","maxIterations":2.0,"budgetMs":7000.0,"measuredEtaMs":null}]}}';
        switch Gql.modeConfigList(body) {
            case Ok(configs):
                Assert.equals(2, configs[0].maxIterations);
                Assert.equals(7000, configs[0].budgetMs);
            case other: Assert.fail('expected Ok, got $other');
        }
    }

    // ── Request building ────────────────────────────────────────────────────

    function testHostileQueryTextSurvivesEncoding() {
        // A user's question goes into variables verbatim. Quotes, newlines,
        // backslashes and non-BMP characters all have to come back unchanged —
        // and must not be able to terminate the JSON string early.
        final nasty = 'He said "hi"\n\tpath\\to\\file — emoji 😀 </script>  ';
        final request = Gql.startSearch(nasty, "chat-id", "message-id", "speed");
        final decoded = Json.parse(Gql.body(request));

        Assert.equals(nasty, decoded.variables.q);
        Assert.equals("chat-id", decoded.variables.c);
        Assert.equals("speed", decoded.variables.o);
        Assert.equals(request.query, decoded.query);
    }

    function testBodyIsValidJsonForEveryBuilder() {
        final requests = [
            Gql.startSearch("q", "c", "m", "balanced"),
            Gql.chats(), Gql.bookmarkedChats(), Gql.archivedChats(), Gql.trashedChats(),
            Gql.chat("id"), Gql.messages("id"),
            Gql.toggleChatBookmark("id"), Gql.archiveChat("id"),
            Gql.trashChat("id"), Gql.restoreChat("id"),
            Gql.purgeChat("id"), Gql.deleteChat("id"),
            Gql.modeConfigs(), Gql.updateModeConfig("speed", 3, 9000), Gql.resetModeConfig("speed"),
            Gql.providers()
        ];
        for (r in requests) {
            final parsed = Json.parse(Gql.body(r));
            Assert.equals(r.query, parsed.query);
            Assert.isTrue(Reflect.isObject(parsed.variables), 'variables not an object for: ${r.query}');
        }
    }

    function testFollowUpHistoryIsCarriedIntoVariables() {
        final history = [{role: "user", content: 'first "question"'}, {role: "assistant", content: "answer"}];
        final request = Gql.startSearch("follow up", "c", "m", "quality", history);
        final vars = Json.parse(request.variables);

        Assert.equals(2, (vars.h : Array<Dynamic>).length);
        Assert.equals("user", vars.h[0].role);
        Assert.equals('first "question"', vars.h[0].content);
    }

    function testOmittedHistoryEncodesAsAnEmptyListNotNull() {
        // The mutation's history arg defaults to [] server-side; sending null
        // would be a different value, so the builder must not leak the absence.
        final vars = Json.parse(Gql.startSearch("q", "c", "m", "speed").variables);
        Assert.same([], (vars.h : Array<Dynamic>));
    }

    // ── Helpers ─────────────────────────────────────────────────────────────

    function okChat(fixture:String, field:String):Chat {
        return switch Gql.chatChanged(Fixtures.graphql(fixture), field) {
            case Ok(chat): chat;
            case other: Assert.fail('$fixture: expected Ok, got $other'); null;
        }
    }
}
