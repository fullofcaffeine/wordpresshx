package wordpresshx.cli.project.development;

import haxe.DynamicAccess;

/** Fully derived, no-shell launch and optional owned-resource cleanup. */
typedef DevelopmentProcessLaunch = {
	final executable:String;
	final arguments:Array<String>;
	final workingDirectory:String;
	final environment:DynamicAccess<String>;
	final ownership:DevelopmentProcessOwnership;
	final cleanup:Null<(Void->Void)->Void>;

	/**
		What may still run when wphx dev exits without running `cleanup` (a
		second Ctrl-C), with the command that stops it; null when nothing
		outlives the process.
	**/
	final leftWithoutCleanup:Null<String>;

	/** The admin account of a WordPress site that the provider installs, or null. */
	final adminLogin:Null<WordPressAdminLogin>;

	/**
		Give the running service the plugin that the project's last build
		published, before its pages reload (PluginGenerations); null when the
		service runs no generated plugin. It throws a `CliFailure`, and the
		service keeps the plugin it had, when that fails.
	**/
	final publishPlugin:Null<DevelopmentProject->Void>;
}

/**
	The administrator of a development WordPress site. The site keeps the
	password until `wphx dev --fresh` (WordPressSite), and listens on
	127.0.0.1 only.
**/
typedef WordPressAdminLogin = {
	final user:String;
	final password:String;
}

/**
 * Selects the operating-system lifetime boundary for one launched service.
 *
 * External tools may create workers and watchers, so their complete process
 * group belongs to WordPressHx. A provider with a stronger native cleanup
 * transaction, such as Docker Compose, retains its direct-child boundary.
 */
enum DevelopmentProcessOwnership {
	DirectChild;
	OwnedProcessTree;
}
