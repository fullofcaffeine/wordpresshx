package negative;

import fixture.notices.Sync;
import wordpresshx.WordPress;

/** The notice of `Sync.welcome` is shown by a generated method `notice_welcome`. */
final class NoticeMethodNameTaken {
	public static final definition = WordPress.plugin({
		hooks: [Hook.action(Hooks.init, notice_welcome)],
		notices: [AdminNotice.of(Sync.welcome)]
	});

	public static function notice_welcome():Void {}
}
