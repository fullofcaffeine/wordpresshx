package wordpress.hx.gutenberg.editor;

import wordpress.hx.gutenberg.components.SelectControlProps.SelectOption;

/**
	One post meta field of a `PostMetaPanel`: its meta key, its translated
	label, its default (what a post without a stored value reads), and how to
	read it from the post's meta record and make the partial record that
	edits it. `IntMeta` also has the translated help text that the number
	field shows while its text is not a whole number in range. `ChoiceMeta`
	is a `String` that holds one of the values of `choices`.
**/
enum PostMetaField<Meta> {
	TextMeta(key:String, label:String, defaultValue:String, read:Meta->Null<String>, write:String->Meta);
	IntMeta(key:String, label:String, defaultValue:Int, help:String, read:Meta->Null<Int>, write:Int->Meta);
	ChoiceMeta(key:String, label:String, defaultValue:String, choices:Array<SelectOption>, read:Meta->Null<String>, write:String->Meta);
	BoolMeta(key:String, label:String, defaultValue:Bool, read:Meta->Null<Bool>, write:Bool->Meta);
}
