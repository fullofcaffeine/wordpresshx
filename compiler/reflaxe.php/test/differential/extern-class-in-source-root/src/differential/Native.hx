package differential;

/**
	An extern class inside the application source root.

	Reflaxe never emits an extern class, and Haxe inlines `twice` at each call.
	reflaxe.php still checks the class, but must not read its file: the test
	runner rewrites this file with CRLF line endings (see `../../crlf-sources`),
	which reflaxe.php rejects only in files whose code it emits.
**/
extern class Native {
	public static inline function twice(value:Int):Int {
		return value + value;
	}
}
