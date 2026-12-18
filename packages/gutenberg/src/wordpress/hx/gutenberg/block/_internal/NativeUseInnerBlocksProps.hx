package wordpress.hx.gutenberg.block._internal;

import wordpress.hx.gutenberg.block.BlockElementProps;
import wordpress.hx.gutenberg.block.InnerBlocksElementProps;

/**
	Exact `useInnerBlocksProps` export of `@wordpress/block-editor` 15.13.0,
	callable in an edit view, with `.save` for a save view. Only the code that
	`InnerBlocksProps.edit` and `InnerBlocksProps.save` write calls it.
**/
@:jsRequire("@wordpress/block-editor", "useInnerBlocksProps")
extern class NativeUseInnerBlocksProps {
	@:selfCall public static function edit(props:BlockElementProps, options:InnerBlocksOptions):InnerBlocksElementProps;
	public static function save(props:BlockElementProps):InnerBlocksElementProps;
}
