package shop;

/** An errand, the post type `shop_errand`: a place, the minutes it takes, whether it is urgent, whether it is archived, and its size. */
@:structInit final class Errand {
	public final place = "";
	public final minutes = 0;
	public final urgent = false;
	public final archived = false;
	public final size = Size.SmallBag;
}
