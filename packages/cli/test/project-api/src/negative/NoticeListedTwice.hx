package negative;

import fixture.notices.Sync;
import wordpresshx.WordPress;

/** One function is one notice. */
final class NoticeListedTwice {
	public static final definition = WordPress.plugin({
		notices: [
			AdminNotice.of(Sync.welcome, {screens: [Dashboard]}),
			AdminNotice.of(Sync.welcome, {screens: [Plugins]})
		]
	});
}
