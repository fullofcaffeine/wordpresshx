package fixture;

import wordpresshx.WordPress;

/**
	Compiled as the plugin user-role-editor. WordPress fires `user_*` for each
	user field, but none starts with this plugin's slug, so the name is free.
**/
final class LongerPrefix {
	static final roleSaved:ActionHook<(role:String) -> Void> = Hook.declareAction("user_role_editor_saved");

	public static function save():Void {
		roleSaved.fire("author");
	}
}
