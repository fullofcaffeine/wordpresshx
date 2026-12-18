package negative;

import fixture.notices.Sync;
import wordpresshx.WordPress;

/** A class in `screens` names its settings page, so it must be a listed settings class. */
final class NoticeScreenNotSettings {
	public static final definition = WordPress.plugin({
		notices: [AdminNotice.of(Sync.welcome, {screens: [Dashboard, Sync]})]
	});
}
