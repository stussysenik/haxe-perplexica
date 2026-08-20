package perplexica.design.components;

import haxe.ui.components.Button as ToolkitButton;
import haxe.ui.containers.HBox;
import haxe.ui.events.MouseEvent;
import perplexica.design.StyleClass;
import perplexica.state.State.Mode;

/**
    The three-segment optimization-mode selector.

    Code rather than XML, and for a reason that is not about size: the segments
    are *derived* from `Mode.all`, so adding a mode adds a segment. Declaring
    three `<button>`s in XML would put the set of modes in two places and let
    the enum grow a value the selector could never reach.

    Not built on `haxe.ui.containers.ButtonBar`, which is the obvious candidate
    and has exactly these semantics -- but keeps `selectedIndex` as internal
    behaviour state and dispatches `CHANGE` from inside on a click. That makes
    the selector the owner of which mode is active. Here the caller owns it:
    `mode` in, `onModeSelect` out, and a click changes nothing on screen by
    itself. The store advances, sets `mode` back, and the paint follows -- the
    same `UI = f(state)` the reducer already assumes everywhere else.
**/
class ModeSelector extends HBox {
    /**
        The label for a mode.

        The switch is total, so adding a `Mode` fails here with `Unmatched
        patterns` until it has a label -- verified by removing a case, not
        assumed. Note *which* build catches it: this module imports `haxe.ui`
        and so is not on the interpreter suite's reachable set, which means
        `make test` cannot see the error and `make gallery`/`make ios` are what
        enforce it. `Mode.all` is guarded separately in `TestComponentStyles`,
        because a missing list entry is not a type error anywhere.
    **/
    public static function label(mode:Mode):String {
        return switch (mode) {
            case Speed: "Speed";
            case Balanced: "Balanced";
            case Quality: "Quality";
        };
    }

    final buttons:Map<String, ToolkitButton> = [];

    var _mode:Mode;

    /**
        Which mode paints as selected.

        A property in. Pressing a segment does not change it -- see the class
        doc for why that is the point rather than an omission.
    **/
    public var mode(get, set):Mode;

    function get_mode():Mode {
        return _mode;
    }

    function set_mode(value:Mode):Mode {
        _mode = value;
        for (m in Mode.all) {
            var button = buttons.get(m);
            if (button == null) {
                continue;
            }
            if (m == value) {
                button.addClass(StyleClass.MODE_OPTION_SELECTED);
            } else {
                button.removeClass(StyleClass.MODE_OPTION_SELECTED);
            }
        }
        return value;
    }

    /** Called with the pressed mode. Null means the press goes nowhere, which is a valid gallery state. **/
    public var onModeSelect:Mode->Void;

    public function new(mode:Mode = Balanced) {
        super();
        addClass(StyleClass.MODE_SELECTOR);

        for (m in Mode.all) {
            var button = new ToolkitButton();
            button.text = label(m);
            button.addClass(StyleClass.MODE_OPTION);
            // Captured per iteration, so every segment reports its own mode
            // rather than all three reporting the last one.
            button.onClick = function(_:MouseEvent) {
                if (onModeSelect != null) {
                    onModeSelect(m);
                }
            };
            buttons.set(m, button);
            addComponent(button);
        }

        this.mode = mode;
    }
}
