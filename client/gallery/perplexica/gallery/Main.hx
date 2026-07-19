package perplexica.gallery;

import haxe.ui.HaxeUIApp;
import haxe.ui.components.Label;
import perplexica.design.Theme;

class Main {
    public static function main() {
        var app = new HaxeUIApp();
        app.ready(() -> {
            // Installs the emitted token sheet. Also what puts `Theme` on the
            // compiler's reachable set, so the html5 and OpenFL builds actually
            // typecheck it rather than skipping an unreferenced module.
            Theme.apply(Light);

            var label = new Label();
            label.text = "Design system gallery";
            label.styleNames = "text-title text-primary";
            app.addComponent(label);
            app.start();
        });
    }
}
