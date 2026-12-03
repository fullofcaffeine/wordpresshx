package wordpress.hx.gutenberg.block._internal;

import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/**
	A dynamic block registers only its edit view. Gutenberg's default `save`
	returns null, so the editor stores the block as a comment with its
	attributes, and WordPress renders the front end on the server.
**/
private typedef NativeDynamicBlockSettings<Attributes> = {
	final edit:EditProps<Attributes>->BrowserNode;
}

private extern class NativeRegisteredBlock {}

@:jsRequire("@wordpress/blocks", "registerBlockType")
private extern function registerBlockType<Attributes>(name:String, settings:NativeDynamicBlockSettings<Attributes>):Null<NativeRegisteredBlock>;

/** Narrow native registration boundary fed only by `StaticBlockBuilder.registerDynamic`. */
class DynamicBlockRuntime {
	public static inline function register<Attributes>(name:String, edit:EditProps<Attributes>->BrowserNode):Void {
		registerBlockType(name, {edit: edit});
	}
}
