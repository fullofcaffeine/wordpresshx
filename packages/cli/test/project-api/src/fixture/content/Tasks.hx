package fixture.content;

import wordpresshx.WordPress;
import wordpresshx.api.Posts;

/** The sanitize methods of the task meta, each of which gives its own result back unchanged, and save callbacks. */
final class Tasks {
	public static function cleanDue(value:String):String {
		return StringTools.trim(value);
	}

	public static function clampEstimate(value:Int):Int {
		return value < 0 ? 0 : value;
	}

	public static function onSave(postId:Int):Void {}

	public static function noteSave(postId:Int, update:Bool):Void {}

	public static function onRestSave(postId:Int, creating:Bool):Void {}

	public static function onAfterSave(postId:Int, update:Bool):Void {}

	public static function countPostSave():Void {}

	public static function onAnySave(postId:Int):Void {}

	/** A post of a type with pages has a link, and `with` reads the posts of a hidden type as of any other. */
	public static function newest():String {
		final tasks = Posts.list(Task, {perPage: 1});
		final messages = Posts.list(Message, {status: Pending, perPage: 1, with: [Author]});
		return tasks.length == 0 ? "" : tasks[0].link + (messages.length == 0 ? "" : messages[0].title + messages[0].author.name);
	}

	public static function keepState(value:State):State {
		return value == State.Done ? State.Open : value;
	}
}
