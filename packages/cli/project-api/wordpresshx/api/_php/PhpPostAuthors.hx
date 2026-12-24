package wordpresshx.api._php;

#if php
import php.NativeIndexedArray;
import wordpresshx.api.PostAuthor;
import wordpresshx.api._php.Native;

/* The authors of posts, for `with: [Author]`. (No doc comment here, which Haxe would copy into the PHP.) */
@:allow(wordpresshx.api._internal.PostParts)
final class PhpPostAuthors {
	/* The IDs that no user has any more. WordPress does not remember them, and would ask the database again for each post. */
	static final gone:Array<Int> = [];

	/* Reads the users into WordPress's cache, which has them after two queries. */
	static function load(ids:Array<Int>):Void {
		final known = new NativeIndexedArray<Int>();
		for (id in ids) {
			if (id > 0) {
				known.push(id);
			}
		}
		Native.cache_users(known);
	}

	/* The user, or null for no user. `get_userdata` answers false for one who was deleted. */
	static function read(id:Int):Null<PostAuthor> {
		if (id < 1 || gone.contains(id)) {
			return null;
		}
		if (!Native.truthy(Native.get_userdata(id))) {
			gone.push(id);
			return null;
		}
		return {id: id, name: PhpPosts.text(Native.get_the_author_meta("display_name", id))};
	}
}
#end
