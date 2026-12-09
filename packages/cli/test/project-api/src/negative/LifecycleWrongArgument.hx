package negative;

import wordpresshx.WordPress;

final class LifecycleWrongArgument {
	public static final definition = WordPress.plugin({onActivate: activate});

	public static function activate(siteId:Int):Void {}
}
