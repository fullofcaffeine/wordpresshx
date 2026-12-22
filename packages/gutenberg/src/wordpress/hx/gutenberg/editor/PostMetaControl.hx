package wordpress.hx.gutenberg.editor;

import wordpress.hx.gutenberg.react.ReactTypes.ReactNode;

/**
	One field of a `PostMetaPanel` whose fields have `controls`
	(`PostMetaPanel.registerWithControls`), and how the panel shows it: with
	the panel's own control for its type, with none (`Hidden`), or with a
	component of the plugin's own that receives the field's `MetaControl`.
	`Own*` has the parts of the field that `PostMetaField` has, without the
	help text that only the panel's number field shows.
**/
enum PostMetaControl<Meta> {
	/** The panel's own control of the field, as in a panel without `controls`. */
	Generated(field:PostMetaField<Meta>);

	/** No control (`Hidden`). The field still counts for a save, which leaves out its value while it reads as null. */
	Omitted(field:PostMetaField<Meta>);

	/** A `String` field with the plugin's component `view`. */
	OwnText(key:String, label:String, defaultValue:String, read:Meta->Null<String>, write:String->Meta, view:MetaControl<String>->ReactNode);

	/** An `Int` field with the plugin's component `view`. */
	OwnInt(key:String, label:String, defaultValue:Int, read:Meta->Null<Int>, write:Int->Meta, view:MetaControl<Int>->ReactNode);

	/** A `Bool` field with the plugin's component `view`. */
	OwnBool(key:String, label:String, defaultValue:Bool, read:Meta->Null<Bool>, write:Bool->Meta, view:MetaControl<Bool>->ReactNode);
}
