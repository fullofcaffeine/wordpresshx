package negative;

import wordpresshx.WordPress;
import wordpress.hx.hxx.ServerMarkup;

/** What another plugin returned is text, never HTML that a page prints as it is. */
final class FireResultAsMarkup {
	public static final badge:FilterHook<(label:String, count:Int) -> String> = Hook.declareFilter("hook_tracer_badge");

	public static function markup():ServerMarkup {
		return badge.apply("New", 3);
	}
}
