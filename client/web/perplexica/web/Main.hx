package perplexica.web;

import haxe.ui.HaxeUIApp;
import haxe.ui.components.Label;

class Main {
    public static function main() {
        var app = new HaxeUIApp();
        app.ready(() -> {
            var label = new Label();
            label.text = "Perplexica — Haxe client";
            app.addComponent(label);
            app.start();
        });
    }
}
