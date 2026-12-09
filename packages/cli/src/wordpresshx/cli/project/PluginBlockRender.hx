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
	The markup-package function that renders a dynamic block on the server:
	it takes the block's attributes as one record, whose fields are
	`parameters` in declaration order, and then the settings objects.
**/
typedef PluginBlockRender = {
	final className:String;
	final methodName:String;

	/** The name of the parameter that receives the attributes record. */
	final attributesName:String;

	final parameters:Array<PluginBlockAttribute>;
	final settings:Array<wordpresshx.plan.PluginPlan.PluginSettingsParameter>;
}
