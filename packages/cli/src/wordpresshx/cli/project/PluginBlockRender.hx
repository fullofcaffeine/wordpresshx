package wordpresshx.cli.project;

/** The type of a dynamic block attribute, with the default its `block.json` declares. */
enum PluginBlockValue {
	BlockString(defaultValue:String);
	BlockInt(defaultValue:Int);
	BlockBool(defaultValue:Bool);
}

/** One attribute of a dynamic block, as WordPress reads it from `block.json`. */
typedef PluginBlockAttribute = {
	final name:String;
	final value:PluginBlockValue;
}

/**
	The markup-package function that renders a dynamic block on the server,
	and the block's attributes in the order the function takes them (the
	order the attribute class declares them).
**/
typedef PluginBlockRender = {
	final className:String;
	final methodName:String;
	final parameters:Array<PluginBlockAttribute>;
}

/**
	What the plugin plan records for one dynamic block's render function: the
	plugin settings it takes after the block's attributes, in order.
**/
typedef PluginRenderSettings = {
	final block:String;
	final className:String;
	final methodName:String;
	final settings:Array<PluginSetting>;
}
