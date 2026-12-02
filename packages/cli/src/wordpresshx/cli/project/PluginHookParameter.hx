package wordpresshx.cli.project;

/** One required, natively typed hook callback parameter. */
class PluginHookParameter {
	public final name:String;
	public final type:PluginHookValue;

	public function new(name:String, type:PluginHookValue) {
		this.name = name;
		this.type = type;
	}
}
