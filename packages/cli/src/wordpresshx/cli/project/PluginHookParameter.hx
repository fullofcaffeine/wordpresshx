package wordpresshx.cli.project;

/**
	One required, natively typed parameter of a callback that a generated
	adapter calls.

	A parameter of a hook callback, route handler, or render function whose
	name starts with the plugin's option prefix is a setting parameter: the
	adapter passes that setting's stored value, as its field shows it,
	instead of a WordPress argument.
**/
class PluginHookParameter {
	public final name:String;
	public final type:PluginHookValue;
	public final setting:Bool;

	public function new(name:String, type:PluginHookValue, setting:Bool = false) {
		this.name = name;
		this.type = type;
		this.setting = setting;
	}
}
