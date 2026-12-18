package wordpress.hx.gutenberg.block._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;

/**
	Builds `CoreBlock`: one value for each block that WordPress registers in
	the profile that `-D wordpress_hx_profile` selects, read from that
	profile's core block list (`BlockInputs.coreBlockNames`). The value's
	name is the block name after `core/` in PascalCase, so `core/list-item`
	is `ListItem`, and its value is the block name.
**/
class CoreBlockBuilder {
	public static function build():Array<Field> {
		final position = Context.currentPos();
		final profileId = Context.definedValue("wordpress_hx_profile");
		if (profileId == null || profileId == "" || profileId == "1") {
			Context.error("WPX6130: CoreBlock needs -D wordpress_hx_profile=<profile>.", position);
		}
		final fields = Context.getBuildFields();
		final names = BlockInputs.coreBlockNames(profileId, position);
		// A compile server types CoreBlock again when the list changes.
		Context.registerModuleDependency(Context.getLocalModule(), Context.resolvePath("wordpress/hx/gutenberg/profile/" + profileId + ".core-blocks.json"));
		for (name in names) {
			fields.push({
				name: valueName(name),
				doc: "`" + name + "`.",
				access: [AFinal],
				kind: FVar(null, macro $v{name}),
				pos: position
			});
		}
		return fields;
	}

	/** `core/list-item` is `ListItem`. */
	public static function valueName(name:String):String {
		return [
			for (part in name.substr("core/".length).split("-"))
				part.charAt(0).toUpperCase() + part.substr(1)
		].join("");
	}
}
#end
