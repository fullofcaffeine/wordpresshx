package wordpress.hx.gutenberg.block._internal;

import wordpress.hx.gutenberg.block.Orientation;
import wordpress.hx.gutenberg.block.TemplateLock;

/** The options of `useInnerBlocksProps` that `InnerBlocksProps.edit` passes: each only when it is written. */
typedef InnerBlocksOptions = {
	@:ts.optional
	@:optional final template:Array<TemplateBlock>;
	@:ts.optional
	@:optional final templateLock:TemplateLock;
	@:ts.optional
	@:optional final orientation:Orientation;
}
