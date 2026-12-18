package negative;

import fixture.notices.Sync;
import wordpresshx.WordPress;

/** Every user has `exist`: leave `capability` out instead. */
final class NoticeCapabilityRefused {
	public static final definition = WordPress.plugin({
		notices: [AdminNotice.of(Sync.welcome, {capability: Capability.custom("exist")})]
	});
}
