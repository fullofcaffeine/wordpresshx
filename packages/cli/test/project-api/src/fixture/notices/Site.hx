package fixture.notices;

import fixture.notices.Success;
import wordpresshx.WordPress;

/**
	Positive tracer: four admin notices beside one settings page. A text
	notice with a type, a capability, and the Dashboard, the Plugins screen
	and the settings page as its screens; a server HXX notice on the
	settings page only, whose type is written where a class named `Success`
	is imported; a text notice with no options, which shows on every screen
	to every user as an `info` notice; and a dismissible `error` notice
	whose capability is a custom one.
**/
final class Site {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(SyncSettings)],
		notices: [
			AdminNotice.of(Sync.missingKey, {type: Warning, capability: ManageOptions, screens: [Dashboard, Plugins, SyncSettings]}),
			AdminNotice.of(fixture.markup.SyncNotice.connected, {type: Success, dismissible: false, screens: [SyncSettings]}),
			AdminNotice.of(Sync.welcome),
			AdminNotice.of(Sync.quota_exceeded, {type: Error, dismissible: true, capability: Capability.custom("manage_sync")})
		]
	});
}
