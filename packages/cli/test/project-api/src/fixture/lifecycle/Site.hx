package fixture.lifecycle;

import wordpresshx.WordPress;

/**
	Positive tracer: activation, deactivation, and uninstall callbacks beside
	a settings page whose options uninstalling keeps. The activation callback
	takes whether WordPress activates the plugin for the whole network, then
	the settings; the deactivation callback is also an init callback, so the
	two share one adapter method.
**/
final class Site {
	public static final definition = WordPress.plugin({
		hooks: [Hook.action(Hooks.init, Setup.clearCache)],
		settings: [SettingsPage.of(SetupSettings)],
		onActivate: Setup.activate,
		onDeactivate: Setup.clearCache,
		onUninstall: Setup.cleanup,
		keepDataOnUninstall: true
	});
}
