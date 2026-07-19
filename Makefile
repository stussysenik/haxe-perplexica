.PHONY: web gallery ios test typegate tokengate check clean dev

web:
	haxe build/web.hxml
	cp client/web/index.html out/web/index.html

dev: web
	node scripts/dev-server.js

gallery:
	haxe build/gallery.hxml
	cp client/gallery/index.html out/gallery/index.html

# Type-checks the shared + design sources against the OpenFL backend that the
# real iOS build uses. The device build itself goes through lime (task 5.1).
ios:
	haxe build/ios.hxml

test:
	haxe build/test.hxml

# `Dynamic` erases the type system, so the shared core confines it to the two
# modules that sit on the JSON boundary and must accept whatever arrives. Two
# separate conditions, because they fail differently: leaking it into a *public*
# signature pushes untyped values onto every caller, while introducing it in a
# third module means a new place is parsing JSON instead of reusing the decoders.
typegate:
	@if grep -rn 'Dynamic' shared/ | grep -E '\<public\>' ; then \
		echo "typegate: Dynamic in a public signature in shared/"; exit 1; fi
	@if grep -rln 'Dynamic' shared/ | grep -vE 'protocol/(Decode|Gql)\.hx$$' ; then \
		echo "typegate: Dynamic outside the JSON-boundary modules"; exit 1; fi
	@echo "typegate: ok"

# The design layer's contract is that every visual value traces to a named
# token. Two nets, because they catch it at different places: the suite's
# oracles scan the *emitted* stylesheet, while this scans the *sources* -- so a
# literal in a component that never reaches the token sheet still gets caught.
#
# Tokens.hx is the one file allowed to hold literals; that is what it is for.
# Comment lines are filtered out: documenting a conversion with `0x4F46E5 ->
# #4f46e5` is prose, not a theme value, and a gate that cannot tell the
# difference gets silenced rather than fixed.
NOCOMMENT = grep -vE '^[^:]*:[0-9]+:[[:space:]]*(\*|//|/\*)'
NOTTOKENS = grep -v 'design/perplexica/design/Tokens\.hx'

tokengate:
	@if grep -rnE '0x[0-9A-Fa-f]{6}' design/ | $(NOCOMMENT) | $(NOTTOKENS) ; then \
		echo "tokengate: color literal outside Tokens.hx"; exit 1; fi
	@if grep -rnE '"#[0-9A-Fa-f]{3,8}"' design/ | $(NOCOMMENT) ; then \
		echo "tokengate: hand-written hex string in design/"; exit 1; fi
	@if grep -rnE '"[0-9]+(\.[0-9]+)?px"' design/ | $(NOCOMMENT) | $(NOTTOKENS) ; then \
		echo "tokengate: length literal outside Tokens.hx"; exit 1; fi
	@echo "tokengate: ok"

check: test typegate tokengate web gallery ios

clean:
	rm -rf out
