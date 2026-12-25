package wordpresshx.cli.project;

/** The type of a dynamic block attribute, with the default its `block.json` declares. */
enum PluginBlockValue {
	BlockString(defaultValue:String);

	/** A closed set: one of `words`, the attribute's `enum` in `block.json`. */
	BlockChoice(defaultValue:String, words:Array<String>);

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
	`parameters` in declaration order, then the block's context record when
	the block declares one, then its inner content when it takes it, then
	the result of `loader` when the block has one, and then the settings
	objects.
**/
typedef PluginBlockRender = {
	final className:String;
	final methodName:String;

	/** The name of the parameter that receives the attributes record. */
	final attributesName:String;

	/** The attributes class, such as `recipe.cards.Recipe`, which the loader takes in the private runtime. */
	final attributesClass:String;

	final parameters:Array<PluginBlockAttribute>;

	/** The context values the block uses, which `block.json` lists in `usesContext`, with their defaults; null when it declares none. */
	final context:Null<wordpresshx.plan.PluginPlan.PluginBlockContext>;

	/** Whether the render function takes the block's inner content (`BlockContent`). */
	final takesContent:Bool;

	final settings:Array<wordpresshx.plan.PluginPlan.PluginSettingsParameter>;
	final loader:Null<wordpresshx.plan.PluginPlan.PluginLoader>;
}
