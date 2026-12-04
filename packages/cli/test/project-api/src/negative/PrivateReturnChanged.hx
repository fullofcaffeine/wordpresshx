package negative;

/**
	Compiled with a planned signature that returns Void
	(wordpress-hx-private-callbacks): a rewritten plan that turns this
	filter callback into an action. The adapter would drop the result, and
	WordPress would get null as the filtered value.
**/
final class PrivateReturnChanged {
	public static function decorate(title:String):String {
		return title;
	}
}
