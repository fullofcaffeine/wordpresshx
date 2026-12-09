package fixture.editor;

/** A static block's attributes in the editor package: the server compiles read only the class name. */
final class FAQItem {
	@:wpSource(wordpress.hx.gutenberg.block.AttributeSource.Text)
	@:wpSelector("p")
	@:wpDefault("")
	public final question:String;

	private function new(question:String) {
		this.question = question;
	}
}
