package wordpresshx;

/**
	The first extern that the running test of `wphx test` reached. It is apart
	from the runner, since a class can reach an extern while JavaScript still
	loads the runner.
**/
class ReachedExtern {
	/** What to say about it, or null. */
	public static var message:Null<String> = null;

	/** Keep the message, so that the test fails also when the code under test catches the error. */
	public static function by(text:String):haxe.Exception {
		message = message ?? text;
		return new haxe.Exception(text);
	}
}
