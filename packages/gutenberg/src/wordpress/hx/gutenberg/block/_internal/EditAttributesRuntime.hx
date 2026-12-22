package wordpress.hx.gutenberg.block._internal;

import wordpress.hx.gutenberg.block.EditProps;

/** Erased native partial-object boundary reached only after macro validation. */
@:access(wordpress.hx.gutenberg.block.EditProps)
class EditAttributesRuntime {
	public static inline function apply<Attributes>(props:EditProps<Attributes>, update:{}):Void {
		props.setAttributes(update);
	}

	/**
		As `apply`, for an update with an enum attribute, which holds the
		`@:wpValue` string that WordPress stores where TypeScript expects the
		constructor. It is not inline: the parameter's type hides the string.
	**/
	public static function applyStored<Attributes>(props:EditProps<Attributes>, update:{}):Void {
		props.setAttributes(update);
	}
}
