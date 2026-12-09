package lifecycle.probe;

/**
	The lifecycle callbacks. Each appends what it received to the journal,
	the option lifecycle_probe_journal, which is the plugin's own data
	outside its settings. Uninstalling deletes the journal through
	`cleanup` and records each site it ran on in a network option, which
	the test reads after the plugin is gone.
**/
final class Probe {
	static inline final JOURNAL = "lifecycle_probe_journal";
	static inline final CLEANED = "lifecycle_probe_cleaned";

	public static function activate(networkWide:Bool, settings:ProbeSettings):Void {
		record("activate network=" + networkWide + " greeting=" + settings.greeting);
	}

	public static function deactivate(networkDeactivating:Bool):Void {
		record("deactivate network=" + networkDeactivating);
	}

	public static function cleanup():Void {
		Wp.delete_option(JOURNAL);
		Wp.update_site_option(CLEANED, text(Wp.get_site_option(CLEANED, "")) + "site " + Wp.get_current_blog_id() + ";");
	}

	static function record(entry:String):Void {
		Wp.update_option(JOURNAL, text(Wp.get_option(JOURNAL, "")) + entry + ";", false);
	}

	static function text(value:OptionValue):String {
		return Wp.is_string(value) ? Wp.strval(value) : "";
	}
}
