package wordpress.hx.gutenberg.editor;

/**
	What a plugin's PHP tells the block editor about the post that it opens, in
	the editor settings (`block_editor_settings_all`): the post's ID, and the
	meta keys that the current user may write in it (`edit_post_meta`), the
	check that the REST API makes before it writes a meta value.
**/
typedef PostMetaAccess = {
	final postId:Int;
	final writable:Array<String>;
}
