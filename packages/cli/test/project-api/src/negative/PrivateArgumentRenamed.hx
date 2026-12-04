package negative;

/**
	The private compile's view of a rewritten plan (the test passes it as
	wordpress-hx-private-callbacks): admin_menu's WordPress argument `context`
	turned into a settings object, so the adapter would pass settings where
	WordPress passes the context. The real method decides.
**/
final class PrivateArgumentRenamed {
	public static function noteMenu(context:String):Void {
		Sys.println(context);
	}
}
