package perplexica.design.components;

import haxe.ui.components.Button as ToolkitButton;
import perplexica.design.StyleClass;

/**
    A button variant, carried as the style class that paints it.

    Modelling the variant *as* its class rather than mapping an enum to a string
    in a switch removes the one place the two could disagree, and makes the
    swap in `set_variant` a plain class exchange.
**/
enum abstract ButtonVariant(String) to String {
    var Primary = StyleClass.BTN_PRIMARY;
    var Secondary = StyleClass.BTN_SECONDARY;
    var Ghost = StyleClass.BTN_GHOST;
    var Danger = StyleClass.BTN_DANGER;
}

/**
    The product's button.

    Extends the toolkit's `Button` rather than rebuilding one on a `Box`:
    pointer handling, focus, and the `:hover`/`:disabled` pseudo-classes are
    already implemented there and already work on both backends. What this adds
    is the variant contract and the token-derived paint.

    Stateless: it holds a variant (which is configuration, set by the caller and
    never changed by interaction) and dispatches clicks. It decides nothing.
**/
class Button extends ToolkitButton {
    var _variant:ButtonVariant;

    /** Swapping this exchanges one variant class for another. **/
    public var variant(get, set):ButtonVariant;

    function get_variant():ButtonVariant {
        return _variant;
    }

    function set_variant(value:ButtonVariant):ButtonVariant {
        if (_variant != null) {
            removeClass(_variant);
        }
        _variant = value;
        addClass(value);
        return value;
    }

    public function new(text:String = "", variant:ButtonVariant = Primary) {
        super();
        addClass(StyleClass.BTN);
        this.variant = variant;
        this.text = text;
    }
}
