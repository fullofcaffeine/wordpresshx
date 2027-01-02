package wordpress.hx.gutenberg.editor;

import genes.react.Tuple2;
import genes.react.Tuple3;
import genes.ts.Unknown;

@:jsRequire("@wordpress/core-data", "useEntityProp")
private extern function useEntityProp<T>(kind:String, name:String, prop:String):Tuple2<Null<T>, T->Void>;

/** The same hook, including the saved REST property before edits. */
@:jsRequire("@wordpress/core-data", "useEntityProp")
private extern function useMetaProp<T>(kind:String, name:String, prop:String):Tuple3<Null<T>, T->Void, Unknown>;

/**
	Exact `@wordpress/core-data` 7.40.0 `useEntityProp` boundary for the post
	that the editor edits: a property of its edited record, and the function
	that edits it. The post comes from the editor's entity provider, which
	wraps every editor plugin. An edit is an `editEntityRecord` of the post,
	which adds an undo level and marks the post as changed. core-data merges
	an edit of `meta` into the post's meta for the edit itself, but keeps the
	edit as given for Redo, which then replaces the post's meta with it: an
	edit of `meta` must pass the whole object (`PostMetaPanel`). The value is
	null until the record has loaded. The
	value's type is the caller's claim about the REST API's JSON, so callers
	check each value they read.
**/
class EntityProp {
	/** Only the meta panel needs the third item. It checks the saved JSON before reading any key. */
	@:allow(wordpress.hx.gutenberg.editor.PostMetaPanel)
	static inline function metaOfPost<T>(postType:PostTypeName):Tuple3<Null<T>, T->Void, Unknown> {
		return useMetaProp("postType", postType.toString(), "meta");
	}

	public static inline function ofPost<T>(postType:PostTypeName, prop:String):Tuple2<Null<T>, T->Void> {
		return useEntityProp("postType", postType.toString(), prop);
	}
}
