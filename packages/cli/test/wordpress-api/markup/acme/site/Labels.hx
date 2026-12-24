package acme.site;

import wordpresshx.WordPress;

/** Ordinary plugin code outside the markup package, which may fire the plugin's hooks. */
final class Labels {
	public static final badge:FilterHook<(label:String) -> String> = Hook.declareFilter("api_test_badge");

	public static function filtered(label:String):String {
		return badge.apply(label);
	}
}
