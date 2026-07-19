package perplexica.web;

import haxe.ui.HaxeUIApp;
import haxe.ui.components.Label;
import perplexica.design.Theme;

class Main {
    public static function main() {
        var app = new HaxeUIApp();
        app.ready(() -> {
            Theme.apply(Light);

            var label = new Label();
            label.text = "Perplexica — Haxe client";
            label.styleNames = "text-title text-primary";
            app.addComponent(label);
            app.start();
        });
    }
}
