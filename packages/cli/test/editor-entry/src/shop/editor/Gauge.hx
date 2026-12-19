package shop.editor;

/**
	A gauge whose variations set an enum, a float, a negative integer and
	arrays, and whether it is open, which the editor does not save.
**/
@:structInit final class Gauge {
	@:wpDefault(shop.editor.GaugeAccent.Plain)
	public final accent:GaugeAccent;
	public final ratio = 0.5;
	public final offset = 0;
	public final marks:Array<Int> = [];
	public final accents:Array<GaugeAccent> = [];
	@:wpRole(wordpress.hx.gutenberg.block.AttributeRole.Local)
	public final open = false;
}
