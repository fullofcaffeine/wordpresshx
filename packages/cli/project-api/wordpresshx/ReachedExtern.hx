package wordpresshx;

/**
	The first extern that the running test of `wphx test` reached. It is apart
	from the runner, since a class can reach an extern while JavaScript still
	loads the runner.
**/
class ReachedExtern {
	/** What to say about it, or null. It has no initial value, which could run after that of a class that reaches an extern. */
	public static var message:Null<String>;

	/** Keep the message, so that the test fails also when the code under test catches the error. */
	public static function by(text:String):haxe.Exception {
		message = message ?? text;
		return new haxe.Exception(text);
	}

	/** The initial value of a static field of Haxe's own PHP classes, or null when it needs PHP. No test asked for it, so it leaves no message. */
	public static function initial<T>(value:() -> T):Null<T> {
		final before = message;
		final result = try value() catch (_:haxe.Exception) null;
		message = before;
		return result;
	}
}
