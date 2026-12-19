package shop.editor;

/** A gauge whose variations set an enum, a float, a negative integer and an array. */
@:structInit final class Gauge {
	@:wpDefault(shop.editor.GaugeAccent.Plain)
	public final accent:GaugeAccent;
	public final ratio = 0.5;
	public final offset = 0;
	public final marks:Array<Int> = [];
}
