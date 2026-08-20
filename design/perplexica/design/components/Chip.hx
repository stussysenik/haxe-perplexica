package perplexica.design.components;

import haxe.ui.components.Button as ToolkitButton;
import perplexica.design.StyleClass;

/**
    A pill-shaped, tappable label: suggestions, filters, tags.

    Built on the toolkit's `Button` for the same reason `Button` is -- it is
    genuinely a thing you press, and reimplementing pointer handling on a `Box`
    to avoid the name would be reimplementing it badly.

    Selection is painted from an explicit class rather than the toolkit's
    `:selected` pseudo-class. `Button.selected` is behaviour state that `toggle`
    can flip from inside on a click, which would make the chip's appearance
    disagree with the caller's model the moment those two diverge. `selected`
    here is a property in, and only a property in.
**/
class Chip extends ToolkitButton {
    var _selected:Bool = false;

    /**
        Whether this chip paints as selected.

        Set by the owner from its own model; a click does not change it. The
        owner decides, re-renders, and the chip follows.
    **/
    public var selectedStyle(get, set):Bool;

    function get_selectedStyle():Bool {
        return _selected;
    }

    function set_selectedStyle(value:Bool):Bool {
        _selected = value;
        if (value) {
            addClass(StyleClass.CHIP_SELECTED);
        } else {
            removeClass(StyleClass.CHIP_SELECTED);
        }
        return value;
    }

    public function new(text:String = "", selected:Bool = false) {
        super();
        addClass(StyleClass.CHIP);
        this.text = text;
        this.selectedStyle = selected;
    }
}
