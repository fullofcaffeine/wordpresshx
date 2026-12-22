package recipes;

/** The recipe note as version 1.0.0 stored it: the same markup, and `pinned` as the text `"yes"`. */
@:structInit final class OldRecipeNote {
	@:wpSource(wordpress.hx.gutenberg.block.AttributeSource.Text)
	@:wpSelector(".recipe-note__text")
	public final text:String = "";

	public final pinned:String = "";
}
