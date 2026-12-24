package wordpress.hx.gutenberg.block._internal;

import wordpress.hx.gutenberg.block.EditProps;

/**
	Erased native partial-object boundary reached only after macro validation.
	The update's type is a parameter, as in `EditProps.setAttributes`: Haxe's
	null safety refuses an object literal with fields for a plain `{}`.
**/
@:access(wordpress.hx.gutenberg.block.EditProps)
class EditAttributesRuntime {
	public static inline function apply<Attributes, Update:{}>(props:EditProps<Attributes>, update:Update):Void {
		props.setAttributes(update);
	}

	/**
		As `apply`, for an update with an enum attribute, which holds the
		`@:wpValue` string that WordPress stores where TypeScript expects the
		constructor. It is not inline: the parameter's type hides the string.
	**/
	public static function applyStored<Attributes, Update:{}>(props:EditProps<Attributes>, update:Update):Void {
		props.setAttributes(update);
	}
}
