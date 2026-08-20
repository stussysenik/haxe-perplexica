package perplexica.design.components;

import haxe.ui.containers.Box;
import perplexica.design.StyleClass;

/**
    The shape a skeleton placeholder stands in for, carried as its class.

    Only heights are named. Width is deliberately absent: a placeholder's width
    is a property of the layout it is standing in for, so the caller sets
    `percentWidth` and the skeleton does not pretend to know.
**/
enum abstract SkeletonShape(String) to String {
    var Line = StyleClass.SKELETON_LINE;
    var Title = StyleClass.SKELETON_TITLE;
}

/**
    A pulsing placeholder for content that has not arrived.

    A painted `Box` and nothing more -- the pulse is an emitted `@keyframes`
    animation on the class, not a timer this component runs, so nothing here has
    to be started, stopped, or cleaned up when it is removed mid-stream.
**/
class Skeleton extends Box {
    public function new(shape:SkeletonShape = Line, percentWidth:Float = 100) {
        super();
        addClass(StyleClass.SKELETON);
        addClass(shape);
        this.percentWidth = percentWidth;
    }
}
