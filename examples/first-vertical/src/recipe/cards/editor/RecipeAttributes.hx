package recipe.cards.editor;

/**
	The recipe card's attributes. The block is dynamic, so WordPress keeps
	them in the block comment of the post, and `RecipeCard.render` takes them
	in this order, with these names and types.
**/
final class RecipeAttributes {
	@:wpDefault("Untitled dish")
	public final dish:String;

	@:wpDefault(30)
	public final minutes:Int;

	@:wpDefault(false)
	public final vegetarian:Bool;

	private function new(dish:String, minutes:Int, vegetarian:Bool) {
		this.dish = dish;
		this.minutes = minutes;
		this.vegetarian = vegetarian;
	}
}
