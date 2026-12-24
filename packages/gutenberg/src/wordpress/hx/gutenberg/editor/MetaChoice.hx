package wordpress.hx.gutenberg.editor;

import wordpress.hx.gutenberg.react.ReactTypes.ReactNode;

/**
	A plugin's own control of a post meta field that holds a closed set, an
	enum abstract over `String`: the post's meta holds the words, and the
	control reads and sets the constants.
**/
class MetaChoice {
	/**
		`view` as the control of a `String` field. It receives the constant
		of `constants` whose word the post holds, or `fallback` for another
		word. `wphx build` calls it once for each panel, so React sees one
		component.
	**/
	public static function control<T>(constants:Array<T>, fallback:T, view:MetaControl<T>->ReactNode):MetaControl<String>->ReactNode {
		return control -> {
			final known = constants.filter(constant -> Std.string(constant) == control.value);
			view({
				value: known.length == 0 ? fallback : known[0],
				set: next -> control.set(Std.string(next)),
				label: control.label
			});
		};
	}
}
