package wordpresshx.api._php;

#if php
import wordpresshx.api.PostUpdate;
import wordpresshx.api._internal.TypedWrites;
import wordpresshx.api._php.Native;

/**
	`Posts.update` on PHP: `update_post_meta` and `add_post_meta`, after every
	check.

	Nothing is written while the post type is not registered, because its
	sanitize and auth callbacks are not either, or unless the post still is
	one of that type with a status in `PostStatus`. Then, for a checked
	write, `current_user_can` must allow `edit_post` for the post and
	`edit_post_meta` for the post and each key, which asks the field's
	generated auth callback, as the core REST API does. All of this comes
	before the first write, so a refusal changes nothing.

	WordPress runs the field's sanitize callback in the write. Its functions
	take slashed text (`wp_slash`), and their answer does not say enough
	(`store`).

	Only `TypedWrites`, which the checked expansions call, reaches these
	functions.
**/
@:allow(wordpresshx.api._internal.TypedWrites)
@:access(wordpresshx.api._php.PhpTypedReads)
final class PhpTypedWrites {
	/** The priority of a filter that runs after those of other plugins. */
	static inline final LAST = 2147483647;

	static function update<T>(postId:Int, postType:String, values:Array<MetaValue>, meta:Int->T, checked:Bool):PostUpdate<T> {
		if (!Native.post_type_exists(postType) || PhpTypedReads.known(Native.get_post(postId), [postType]) == null) {
			return Refused;
		}
		if (checked && !allowed(postId, values)) {
			return Refused;
		}
		for (value in values) {
			final text = value.text;
			if (text != null && !store(postId, value.key, text)) {
				return Failed;
			}
		}
		// Code that ran on the write can have removed the post.
		final post = PhpTypedReads.known(Native.get_post(postId), [postType]);
		return post == null ? Failed : Updated(PhpTypedReads.record(post, meta));
	}

	/** Whether the current user may edit the post and write each value given. */
	static function allowed(postId:Int, values:Array<MetaValue>):Bool {
		if (!Native.current_user_can("edit_post", postId)) {
			return false;
		}
		for (value in values) {
			if (value.text != null && !Native.currentUserCanMeta("edit_post_meta", postId, value.key)) {
				return false;
			}
		}
		return true;
	}

	/**
		Write one value; whether WordPress holds it afterwards.

		`update_post_meta` runs the sanitize callback a second time when the
		post has no row for the key, so a new row is added with
		`add_post_meta`. `update_post_meta` answers false for a failure and
		also for a value that is stored already, and a filter of another
		plugin can answer anything in place of the write. In both cases the
		stored value decides: it is compared with the sanitized one, which the
		filter before the write passes, since sanitizing the value again here
		would run the author's method twice.
	**/
	static function store(postId:Int, key:String, text:String):Bool {
		final exists = Native.metadata_exists("post", postId, key);
		final hook = exists ? "update_post_metadata" : "add_post_metadata";
		var sanitized:Null<String> = null;
		var intercepted = false;
		// The last filter to run sees the answer of the others; a write that one of them makes itself comes before.
		final observe = (check:Null<NativeValue>, objectId:NativeValue, metaKey:NativeValue, value:NativeValue) -> {
			if (scalar(objectId) == Std.string(postId) && scalar(metaKey) == key) {
				sanitized = scalar(value);
				intercepted = check != null;
			}
			return check;
		};
		Native.add_filter(hook, observe, LAST, 4);
		final slashed = Native.wp_slash(text);
		final answer = exists ? Native.update_post_meta(postId, key, slashed) : Native.add_post_meta(postId, key, slashed, true);
		Native.remove_filter(hook, observe, LAST);
		if (!intercepted) {
			if (!Native.is_bool(answer) || Native.boolValue(answer)) {
				return true;
			}
			if (!exists) {
				// Another request can have added the row since this one filled its cache: then this one updates it.
				Native.wp_cache_delete(postId, "post_meta");
				return Native.metadata_exists("post", postId, key) && store(postId, key, text);
			}
		}
		return sanitized != null && scalar(Native.get_metadata_raw("post", postId, key, true)) == sanitized;
	}

	/** A string, an int or a bool as the text that the database holds for it; null for any other value. */
	static function scalar(value:Null<NativeValue>):Null<String> {
		return value != null && (Native.is_string(value) || Native.is_int(value) || Native.is_bool(value)) ? Native.strval(value) : null;
	}
}
#end
