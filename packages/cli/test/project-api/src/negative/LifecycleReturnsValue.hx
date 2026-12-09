package negative;

import wordpresshx.WordPress;

final class LifecycleReturnsValue {
	public static final definition = WordPress.plugin({onActivate: activate});

	public static function activate():Bool {
		return true;
	}
}
