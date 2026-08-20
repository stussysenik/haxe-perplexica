package perplexica.design.components;

import haxe.ui.containers.VBox;
import perplexica.design.StyleClass;

/**
    What occupies a region that has nothing in it yet: the pre-search home
    screen, a result set with no sources, a cleared history.

    Deliberately has no illustration slot. It accepts children like any `VBox`,
    so a caller that wants an icon or a call-to-action adds one; baking in an
    image slot would put an asset dependency into a component whose whole job is
    to render when there is nothing to render.
**/
@:build(haxe.ui.macros.ComponentMacros.build("perplexica/design/components/EmptyState.xml"))
class EmptyState extends VBox {
    public var title(get, set):String;

    function get_title():String {
        return titleLabel.text;
    }

    function set_title(value:String):String {
        titleLabel.text = value;
        titleLabel.hidden = value == null || value == "";
        return value;
    }

    public var message(get, set):String;

    function get_message():String {
        return bodyLabel.text;
    }

    function set_message(value:String):String {
        bodyLabel.text = value;
        bodyLabel.hidden = value == null || value == "";
        return value;
    }

    public function new(title:String = "", message:String = "") {
        super();
        addClass(StyleClass.EMPTY_STATE);
        titleLabel.addClass(StyleClass.EMPTY_STATE_TITLE);
        bodyLabel.addClass(StyleClass.EMPTY_STATE_BODY);
        this.title = title;
        this.message = message;
    }
}
