package negative;

/**
	The private compile's view of a rewritten plan (the test passes it as
	wordpress-hx-private-callbacks): admin_menu's WordPress argument `context`
	renamed to the setting hook_tracer_greeting, so the adapter would pass the
	setting where WordPress passes the context. The real method decides.
**/
final class PrivateArgumentRenamed {
	public static function noteMenu(context:String):Void {
		Sys.println(context);
	}
}
