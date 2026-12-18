package negative;

import fixture.notices.Sync;
import wordpresshx.WordPress;

/** A capability read from a variable could be any capability: it is written in the call. */
final class NoticeCapabilityVariable {
	static final CAPABILITY:Capability = ManageOptions;

	public static final definition = WordPress.plugin({
		notices: [AdminNotice.of(Sync.welcome, {capability: CAPABILITY})]
	});
}
