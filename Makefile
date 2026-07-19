.PHONY: web gallery ios test typegate check clean dev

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

check: test typegate web gallery ios

clean:
	rm -rf out
