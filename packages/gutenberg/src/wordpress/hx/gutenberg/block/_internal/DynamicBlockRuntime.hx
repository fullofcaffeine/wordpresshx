package wordpress.hx.gutenberg.block._internal;

import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/**
	A dynamic block registers its edit view and saves only its inner blocks,
	as `core/post-template` does with `InnerBlocks.Content`: WordPress
	renders the block on the server and gives the render callback the inner
	blocks as `$content`. A block without inner blocks saves nothing, so the
	editor stores it as a self-closing comment with its attributes, as with
	Gutenberg's default `save`, which returns null.
**/
private typedef NativeDynamicBlockSettings<Attributes> = {
	final edit:EditProps<Attributes>->BrowserNode;
	final save:() -> BrowserNode;
}

private extern class NativeRegisteredBlock {}

@:jsRequire("@wordpress/blocks", "registerBlockType")
private extern function registerBlockType<Attributes>(name:String, settings:NativeDynamicBlockSettings<Attributes>):Null<NativeRegisteredBlock>;

/** A React component, which only `jsx` takes. */
private extern class NativeComponent {}

/**
	The `InnerBlocks` export of `@wordpress/block-editor` 15.13.0, for its
	`Content` component only: the saved HTML of the block's inner blocks
	(`useInnerBlocksProps.save().children`), or nothing without any. It is
	not an element that author HXX may write.
**/
@:jsRequire("@wordpress/block-editor", "InnerBlocks")
private extern class NativeInnerBlocks {
	static final Content:NativeComponent;
}

/** The element of a component without props, as the JSX runtime that WordPress gives the editor (`react-jsx-runtime`) makes it. */
@:jsRequire("react/jsx-runtime", "jsx")
private extern function jsx(type:NativeComponent, props:{}):BrowserNode;

/** Narrow native registration boundary fed only by `StaticBlockBuilder.registerDynamic`. */
class DynamicBlockRuntime {
	public static inline function register<Attributes>(name:String, edit:EditProps<Attributes>->BrowserNode):Void {
		registerBlockType(name, {edit: edit, save: save});
	}

	/** Every dynamic block's save: its inner blocks, and nothing when it has none. */
	public static function save():BrowserNode {
		return jsx(NativeInnerBlocks.Content, {});
	}
}
