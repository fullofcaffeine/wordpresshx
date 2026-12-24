package fixture.rest;

import wordpresshx.api.Post;
import wordpresshx.api.PostStatus;
import wordpresshx.api.PostType;

typedef Todo = {
	final id:Int;
	final title:String;
	final done:Bool;
}

typedef Greeting = {
	final text:String;
	final times:Int;
}

typedef Label = {
	final text:String;
}

enum abstract Shade(String) {
	final Light = "light";
	final Dark = "dark";
}

enum abstract Rank(Int) {
	final Low = 1;
	final High = 2;
}

/** A nested record, arrays of records and of enum abstracts, and an enum abstract field. */
typedef Board = {
	final title:String;
	final todos:Array<Todo>;
	final shades:Array<Shade>;
	final owner:{final name:String; final rank:Rank;};
}

final class Todos {
	public static function show(id:Int):Todo {
		return {id: id, title: "Todo " + id, done: id % 2 == 0};
	}

	public static function greet(times:Int, name:String):GreetingAlias {
		return {text: "Hello, " + name + "!", times: times};
	}

	/** Null answers 404. */
	public static function find(id:Int):Null<Todo> {
		return id > 10 ? null : show(id);
	}

	public static function label(label:String):Label {
		return {text: label};
	}

	public static function all():Array<Todo> {
		return [show(1), show(2)];
	}

	public static function board():Board {
		return {
			title: "Kitchen",
			todos: all(),
			shades: [Light, Dark],
			owner: {name: "Ada", rank: High}
		};
	}

	/** A record that extends wordpresshx.api.Post, from another file. */
	public static function scored():Array<Scored> {
		return [
			{
				id: 1,
				type: PostType.Post,
				status: PostStatus.Publish,
				title: "Pancakes",
				slug: "pancakes",
				link: "https://example.test/pancakes/",
				date: wordpresshx.api.PostDate.gmt("2026-12-18T09:30:00"),
				authorId: 2,
				parentId: 0,
				menuOrder: 0,
				modified: wordpresshx.api.PostDate.gmt("2026-12-19T09:30:00"),
				score: 3
			}
		];
	}

	/** The same record as an intersection type. */
	public static function ranked():Array<Post & {final score:Int;}> {
		return scored();
	}

	/** A generic typedef that holds itself with another parameter is not a cycle. */
	public static function box():Box<Box<Int>> {
		return {value: {value: 1}};
	}

	public static function named():Named<Array<Named<Int>>> {
		return {name: "outer", value: [{name: "inner", value: 1}]};
	}

	public static function create(body:NewTodo):Todo {
		return {id: body.tags.length, title: body.title, done: body.done};
	}

	public static function replace(id:Int, body:NewTodo):Todo {
		return {id: id, title: body.note == null ? body.title : body.note, done: body.done};
	}

	/** A path value, then the query values, then the body. */
	public static function update(id:Int, query:UpdateOptions, body:TodoChanges):Todo {
		return {id: id, title: body.title == null ? "Todo " + id : body.title, done: body.done == true || query.notify == true};
	}

	public static function remove(id:Int, query:RemoveOptions):Todo {
		return {id: id, title: query.force ? "Deleted" : "Trashed", done: true};
	}

	public static function search(query:TodoSearch):Array<Todo> {
		return [{id: query.page, title: query.text + query.scope, done: query.open}];
	}
}

/** An alias of a record is still a record. */
typedef GreetingAlias = Greeting;

/** Its fields come from two files: Post's, then score here, ordered by each file's path in its class path. */
typedef Scored = {> Post, final score:Int;}

typedef Box<X> = {
	final value:X;
}

typedef Named<X> = {
	final name:String;
	final value:X;
}

/** A JSON body: required and optional fields, an array, an enum abstract and a nested record. */
typedef NewTodo = {
	final title:String;
	final done:Bool;
	final ?note:String;
	final tags:Array<String>;
	final shade:Shade;
	final owner:{final name:String; final rank:Rank;};
}

/** A body whose fields are all optional, for a PATCH that changes only what it sends. */
typedef TodoChanges = {
	final ?title:String;
	@:optional final done:Bool;
	final ?labels:Array<Label>;
}

/** `DELETE /todos/{id}?force=true` deletes; without `force`, the handler reads false. */
typedef RemoveOptions = {
	@:default(false) final force:Bool;
}

typedef UpdateOptions = {
	final ?notify:Bool;
}

typedef Limit = Int;

/** Query values: required, optional and with a default, of each type a query string carries. */
typedef TodoSearch = {
	final text:String;
	@:default(1) final page:Int;
	@:default(-1) final offset:Int;
	final ?done:Bool;
	@:default(Dark) final shade:Shade;
	@:optional final rank:Rank;
	@:default("all") final scope:String;
	@:default(true) final open:Bool;
	@:default(Rank.High) final minimum:Rank;
	final ?limit:Limit;
}
