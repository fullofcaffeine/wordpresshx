package shop.charts.editor;

/** The block's one attribute, which WordPress keeps in the block comment. */
final class Chart {
	@:wpDefault("Sales")
	public final label:String;

	private function new(label:String) {
		this.label = label;
	}
}
