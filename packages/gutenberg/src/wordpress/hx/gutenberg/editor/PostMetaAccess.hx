package wordpress.hx.gutenberg.editor;

import genes.ts.Unknown;
import genes.ts.UnknownNarrow;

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

/**
	Read the plugin's answer from editor settings. Both fields must belong to
	the JSON object. A malformed list item leaves the other keys usable.
**/
function decode(value:Null<Unknown>):Null<PostMetaAccess> {
	if (value == null) {
		return null;
	}
	final record = UnknownNarrow.record(value);
	if (record == null) {
		return null;
	}
	final postId = UnknownNarrow.int32(record.get("postId"));
	final keys = UnknownNarrow.array(record.get("writable"));
	if (postId == null || keys == null) {
		return null;
	}
	final writable:Array<String> = [];
	for (index in 0...keys.length) {
		final key = UnknownNarrow.string(keys.get(index));
		if (key != null) {
			writable.push(key);
		}
	}
	return {postId: postId, writable: writable};
}
