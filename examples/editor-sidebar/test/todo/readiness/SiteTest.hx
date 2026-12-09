package todo.readiness;

final class SiteTest {
	public static function targetIsTyped():Void {
		final target:wordpresshx.WordPress.WordPressTarget = Site.definition.target;
		if (target != wordpresshx.WordPress.WordPressTarget.Plugin) {
			throw new haxe.Exception("plugin target differs");
		}
	}
}
