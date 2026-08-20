package perplexica.gallery;

import haxe.ui.HaxeUIApp;
import haxe.ui.components.Label;
import haxe.ui.containers.VBox;
import perplexica.design.Theme;
import perplexica.design.components.Button;
import perplexica.design.components.Card;
import perplexica.design.components.Chip;
import perplexica.design.components.EmptyState;
import perplexica.design.components.ModeSelector;
import perplexica.design.components.Skeleton;

/**
    The component gallery.

    Every component is instantiated here on purpose rather than for display
    alone: Haxe only compiles what is reachable, so a component nobody
    references is a component neither `make gallery` (html5) nor `make ios`
    (OpenFL) typechecks. Reaching for each one is what makes those two builds a
    real cross-backend proof instead of a compile of `Main`.

    The full states-by-themes matrix and the runtime theme toggle are task 3.5;
    this is the reachability floor that keeps 3.2 honest in the meantime.
**/
class Main {
    public static function main() {
        var app = new HaxeUIApp();
        app.ready(() -> {
            // Installs the emitted token + component sheet, and puts `Theme` on
            // the reachable set so both backends typecheck it.
            Theme.apply(Light);

            var root = new VBox();
            root.styleNames = "perplexica-root";
            root.percentWidth = 100;

            var heading = new Label();
            heading.text = "Design system gallery";
            heading.styleNames = "text-title text-primary";
            root.addComponent(heading);

            root.addComponent(new Button("Primary", Primary));
            root.addComponent(new Button("Secondary", Secondary));
            root.addComponent(new Button("Ghost", Ghost));
            root.addComponent(new Button("Danger", Danger));

            root.addComponent(new Chip("Unselected"));
            root.addComponent(new Chip("Selected", true));

            root.addComponent(new Card("Card title", "Card body copy."));

            var selector = new ModeSelector(Balanced);
            selector.onModeSelect = m -> selector.mode = m;
            root.addComponent(selector);

            root.addComponent(new EmptyState("Nothing here yet", "Ask a question to begin."));

            root.addComponent(new Skeleton(Title, 60));
            root.addComponent(new Skeleton(Line, 100));

            app.addComponent(root);
            app.start();
        });
    }
}
