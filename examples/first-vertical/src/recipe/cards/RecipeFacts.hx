package recipe.cards;

/**
	What a reader sees of a recipe outside its own page. `Kitchen.facts` fills it
	from the post for the REST routes and the blocks. `Link` is `String` in a
	route's answer, and `ValidatedUrl` in markup, which takes no other link.
**/
typedef RecipeFacts<Link> = {
	final id:Int;
	final dish:String;
	final link:Link;

	/** The names of its courses, separated by commas. */
	final courses:String;

	final minutes:Int;
	final servings:Int;
	final vegetarian:Bool;
}
