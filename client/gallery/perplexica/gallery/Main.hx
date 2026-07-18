package perplexica.gallery;

import haxe.ui.HaxeUIApp;
import haxe.ui.components.Label;

class Main {
    public static function main() {
        var app = new HaxeUIApp();
        app.ready(() -> {
            var label = new Label();
            label.text = "Design system gallery";
            app.addComponent(label);
            app.start();
        });
    }
}
