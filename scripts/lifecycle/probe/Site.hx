package lifecycle.probe;

import wordpresshx.WordPress;

/**
	The lifecycle probe: a settings page of two options, and activation,
	deactivation and uninstall callbacks that record what WordPress passed
	them (scripts/lifecycle/test-wordpress.py).
**/
final class Site {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(ProbeSettings)],
		onActivate: Probe.activate,
		onDeactivate: Probe.deactivate,
		onUninstall: Probe.cleanup
	});
}
