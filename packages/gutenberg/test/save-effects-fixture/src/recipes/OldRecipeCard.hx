package recipes;

/** The recipe card as version 1.0.0 stored it: its tags as one comma-separated string. */
@:structInit final class OldRecipeCard {
	public final title:String = "";
	public final tags:String = "";
	@:native("minutes")
	public final minutes:Int = 0;
}
