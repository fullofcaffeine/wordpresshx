package recipes;

/** The attributes of the recipe card: all of them kept in the block comment. */
@:structInit final class RecipeCard {
	public final title:String = "";
	public final tags:Array<String> = [];
	// Haxe uses the first name. The save view must still read minutes.
	@:native("minutes")
	@:native("duration")
	public final minutes:Int = 0;
	public final servings:Int = 1;
	public final heat:Int = 0;
}
