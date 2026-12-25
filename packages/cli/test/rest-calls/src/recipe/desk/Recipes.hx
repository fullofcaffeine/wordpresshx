package recipe.desk;

import wordpresshx.api.*;

enum abstract Detail(String) {
	final Short = "short";
	final Full = "full";
}

typedef Recipe = {
	final id:Int;
	final title:String;
	final detail:Detail;
}

typedef FindOptions = {
	@:default(Short) final detail:Detail;
	final ?lang:String;
}

typedef Renaming = {
	final title:String;
	final ?note:String;
}

typedef Note = {
	final text:String;
}

/** The route handlers, which run on the server: the texts `server-only` must not be in a script. */
final class Recipes {
	public static function find(id:Int, query:FindOptions):Null<Recipe> {
		final post = Posts.find(Post, id);
		return post == null ? null : {id: post.id, title: post.title, detail: query.detail};
	}

	public static function rename(id:Int, body:Renaming):Recipe {
		return switch Posts.update(Posts.find(Post, id), {title: body.title}) {
			case Updated(post): {id: post.id, title: post.title, detail: Short};
			case _: {id: id, title: "server-only: not renamed", detail: Short};
		}
	}

	public static function note(name:String):Note {
		return {text: "server-only " + name};
	}

	public static function secret():Note {
		return {text: "server-only safe"};
	}

	/** Serves two routes, so no call can name it. */
	public static function newest():Array<Note> {
		return [{text: "server-only newest"}];
	}

	/** Serves no route. */
	public static function count():Note {
		return {text: "server-only count"};
	}
}
