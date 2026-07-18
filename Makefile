.PHONY: web gallery ios test check clean

web:
	haxe build/web.hxml
	cp client/web/index.html out/web/index.html

gallery:
	haxe build/gallery.hxml
	cp client/gallery/index.html out/gallery/index.html

# Type-checks the shared + design sources against the OpenFL backend that the
# real iOS build uses. The device build itself goes through lime (task 5.1).
ios:
	haxe build/ios.hxml

test:
	haxe build/test.hxml

check: test web gallery ios

clean:
	rm -rf out
