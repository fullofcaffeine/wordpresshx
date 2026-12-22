package wordpress.hx.gutenberg.editor;

/**
	What a control of your own in a meta panel receives: one post meta field
	of the post that the block editor opens, of the field's type `T`
	(`String`, `Int` or `Bool`). `Editor.metaPanel(Task, {title, controls})`
	takes, for a field, a component of the editor package that receives it:

	```haxe
	public static function estimate(control:MetaControl<Int>):BrowserNode {
		return <Button onClick={_ -> control.set(control.value + 1)}>{control.label}</Button>;
	}
	```

	The panel renders the component as its own React component, so it may
	call hooks, and only for a user who may write the field, as it does its
	own controls. Each public static member whose type Haxe accepts as
	`MetaControl<T> -> ReactNode` is accepted as a control: also a `final`
	that holds such a function, and one that returns a `String`.
**/
typedef MetaControl<T> = {
	/** The post's value of the field, or the field's default while the post stores none of the field's type. */
	final value:T;

	/**
		Edit the field, as the panel's own controls do: the edit is an undo
		level of the editor, marks the post as changed, and is saved with it.
		A value of another type writes nothing; for an `Int`, that is any
		number that is not a whole number from -2147483648 to 2147483647, such
		as `control.value + 1` at 2147483647.
	**/
	final set:T->Void;

	/** The field's label, translated with the plugin's text domain. */
	final label:String;
}
