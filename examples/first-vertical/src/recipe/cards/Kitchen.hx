package recipe.cards;

import wordpresshx.api.*;
import wordpresshx.I18n.*;

/** The answer of the public conversion route, sent as a JSON object. */
typedef Conversion = {
	final grams:Int;
	final ounces:Int;
}

/** The query of the recipes route, such as `?course=dessert`: the slug of a course. */
typedef RecipeQuery = {
	final ?course:String;
}

/** The body of the route that corrects a recipe: a field that is left out keeps its value. */
typedef Correction = {
	final ?minutes:Int;
	final ?servings:Int;
	final ?vegetarian:Bool;
}

/**
	The plugin's hook callbacks, route handlers and sanitizers. wphx compiles
	this class to PHP and calls each method from generated WordPress adapters
	that check the argument types first.
**/
final class Kitchen {
	static inline final FOOTER_LENGTH = 60;

	/** `the_title`: the name of a recipe comes with its cooking time, "Lemon pancakes (35 min)", unless the settings hide it. */
	public static function labelRecipe(title:String, postId:Int, settings:CardSettings):String {
		final recipe = settings.showTime ? Posts.find(Recipe, postId) : null;
		return recipe == null ? title : tr('$title (${recipe.meta.minutes} min)', {context: "post title"});
	}

	/** `enter_title_here`: the empty title of a new recipe asks for the dish. */
	public static function askForDish(text:String, post:HookPost):String {
		return post.hasType(Recipe) ? tr("Name of the dish") : text;
	}

	/** `GET /recipe-cards/v1/convert/<grams>`, public: grams to whole ounces. */
	public static function convert(grams:Int):Conversion {
		return {grams: grams, ounces: Units.ounces(grams)};
	}

	/** `GET /recipe-cards/v1/recipes`, public: the first 100 published recipes by name, of one course or of all. */
	public static function recipes(query:RecipeQuery):Array<RecipeFacts<String>> {
		final found = Posts.list(Recipe, {
			perPage: Posts.MAX_PER_PAGE,
			orderBy: Title,
			order: Asc,
			term: {taxonomy: Course, slug: query.course}
		});
		return [for (recipe in found) facts(recipe, recipe.link)];
	}

	/** `GET /recipe-cards/v1/recipes/<id>`, public: one recipe that the current user may read. Every other ID answers 404. */
	public static function recipe(id:Int):Null<RecipeFacts<String>> {
		final recipe = Posts.find(Recipe, id);
		return recipe == null ? null : facts(recipe, recipe.link);
	}

	/**
		`PATCH /recipe-cards/v1/recipes/<id>`, for users who write posts: corrects
		the fields of a recipe that the user may edit, and answers the recipe as it
		is now. Every other ID, and a recipe of somebody else, answers 404.
	**/
	public static function correct(id:Int, body:Correction):Null<RecipeFacts<String>> {
		final recipe = Posts.find(Recipe, id);
		return switch Posts.update(recipe, {meta: {minutes: body.minutes, servings: body.servings, vegetarian: body.vegetarian}}) {
			case Updated(recipe): facts(recipe, recipe.link);
			case Refused(_) | Failed(_): null;
		}
	}

	public static function facts<Link>(recipe:PostOf<Recipe>, link:Link):RecipeFacts<Link> {
		final courses = Terms.forPost(Course, recipe) ?? [];
		return {
			id: recipe.id,
			dish: recipe.title,
			link: link,
			courses: [for (course in courses) course.name].join(", "),
			minutes: recipe.meta.minutes,
			servings: recipe.meta.servings,
			vegetarian: recipe.meta.vegetarian
		};
	}

	/** The cooking time and the servings, wherever they are saved from: at least 1. */
	public static function atLeastOne(value:Int):Int {
		return value < 1 ? 1 : value;
	}

	/** The card footer setting: at most 60 characters, without edge spaces. Applying it twice gives the same text. */
	public static function cleanFooter(value:String):String {
		return StringTools.trim(value.substr(0, FOOTER_LENGTH));
	}
}
