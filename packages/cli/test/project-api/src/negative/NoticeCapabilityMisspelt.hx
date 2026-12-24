package negative;

import fixture.notices.Sync;
import wordpresshx.WordPress;

/** Two letters of `install_plugins` are swapped. */
final class NoticeCapabilityMisspelt {
	public static final definition = WordPress.plugin({
		notices: [AdminNotice.of(Sync.welcome, {capability: Capability.custom("isntall_plugins")})]
	});
}
