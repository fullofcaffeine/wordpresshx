package recipes;

/**
	A note under a recipe. `pinned` keeps the note at the top of the editor's
	list; the saved markup does not show it, so the block comment holds it.
**/
@:structInit final class RecipeNote {
	@:wpSource(wordpress.hx.gutenberg.block.AttributeSource.Text)
	@:wpSelector(".recipe-note__text")
	public final text:String = "";

	public final pinned:Bool = false;
}
