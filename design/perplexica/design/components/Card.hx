package perplexica.design.components;

import haxe.ui.containers.VBox;
import perplexica.design.StyleClass;

/**
    A surface that groups content: a bordered, padded box with an optional
    title and body and room for whatever else is added to it.

    Not built on `haxe.ui.containers.Card`. That one is a composite that injects
    its own `card-title-container`, `card-title-label` and `card-title-line`
    children and force-sets `layoutName` to vertical -- structure we would spend
    this class fighting rather than using. A `VBox` we compose is less code and
    no argument.

    Both labels start hidden and appear only when given text, so a card with a
    body and no title does not carry an empty line where the title would be.
**/
@:build(haxe.ui.macros.ComponentMacros.build("perplexica/design/components/Card.xml"))
class Card extends VBox {
    public var title(get, set):String;

    function get_title():String {
        return titleLabel.text;
    }

    function set_title(value:String):String {
        titleLabel.text = value;
        titleLabel.hidden = value == null || value == "";
        return value;
    }

    public var body(get, set):String;

    function get_body():String {
        return bodyLabel.text;
    }

    function set_body(value:String):String {
        bodyLabel.text = value;
        bodyLabel.hidden = value == null || value == "";
        return value;
    }

    /**
        Whether the whole card reads and behaves as one target.

        A property rather than a subclass, because "card" and "card you can
        press" differ by a cursor and a hover border, and that is not a type.
    **/
    public var interactive(get, set):Bool;

    function get_interactive():Bool {
        return hasClass(StyleClass.CARD_INTERACTIVE);
    }

    function set_interactive(value:Bool):Bool {
        if (value) {
            addClass(StyleClass.CARD_INTERACTIVE);
        } else {
            removeClass(StyleClass.CARD_INTERACTIVE);
        }
        return value;
    }

    public function new(title:String = "", body:String = "") {
        super();
        addClass(StyleClass.CARD);
        titleLabel.addClass(StyleClass.CARD_TITLE);
        bodyLabel.addClass(StyleClass.CARD_BODY);
        this.title = title;
        this.body = body;
    }
}
