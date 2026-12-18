package negative;

import fixture.notices.Sync;
import wordpresshx.WordPress;

/** `edit_post` needs a post, and a notice names none. */
final class NoticeCapabilityObject {
	public static final definition = WordPress.plugin({
		notices: [AdminNotice.of(Sync.welcome, {capability: Capability.custom("edit_post")})]
	});
}
