package negative;

/**
	The private compile's view of a rewritten plan (the test passes it as
	wordpress-hx-private-callbacks): two text settings swapped. Both have the
	same type, so only the names show that the adapter would pass each
	setting to the other's parameter.
**/
final class PrivateSettingsSwap {
	public static function note(hook_tracer_greeting:String, hook_tracer_signature:String):Void {
		Sys.println(hook_tracer_greeting + hook_tracer_signature);
	}
}
