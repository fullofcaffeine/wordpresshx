/** The callout as version 0.9.0 stored it, with `tone` in the block comment and `draft` only in the editor. */
@:structInit final class OldCallout {
	@:wpSource(wordpress.hx.gutenberg.block.AttributeSource.Text)
	@:wpSelector(".wphx-callout__message")
	public final text = "";

	public final tone = "";

	@:wpRole(wordpress.hx.gutenberg.block.AttributeRole.Local)
	public final draft = false;
}
