package negative.content;

import wordpresshx.WordPress;

/** Methods and values that the post type declarations name. */
final class Tasks {
	public static final reviewers:Capability = ManageOptions;

	public static function cleanDue(value:String):String {
		return StringTools.trim(value);
	}

	public static function register_post_types():Void {}

	public static function meta_rest_unchanged_hook_tracer_task():Void {}

	public static function onSave(postId:Int):Void {}

	public static function onSaveAgain(postId:Int):Void {}

	public static function onSaveText(postId:Int, update:String):Void {}

	public static function onSaveMore(postId:Int, update:Bool, extra:Int):Void {}

	public static function onRestSave(postId:Int, creating:Bool):Void {}

	public static function onSaveCreating(postId:Int, creating:Bool):Void {}

	public static function onRestSaveUpdate(postId:Int, update:Bool):Void {}

	public static function onSaveFlag(postId:Int, flag:Bool):Void {}

	public static function onAfterSave(postId:Int, update:Bool):Void {}

	public static function rebuild():Void {}
}
