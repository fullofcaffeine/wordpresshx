package recipes;

/** The attributes of the recipe card: all of them kept in the block comment. */
@:structInit final class RecipeCard {
	public final title:String = "";
	public final tags:Array<String> = [];
	@:native("minutes")
	public final minutes:Int = 0;
	public final servings:Int = 1;
	public final heat:Int = 0;
}
