package wordpress.hx.gutenberg.editor;

import genes.react.Tuple2;

@:jsRequire("@wordpress/core-data", "useEntityProp")
private extern function useEntityProp<T>(kind:String, name:String, prop:String):Tuple2<Null<T>, T->Void>;

/**
	Exact `@wordpress/core-data` 7.40.0 `useEntityProp` boundary for the post
	that the editor edits: a property of its edited record, and the function
	that edits it. The post comes from the editor's entity provider, which
	wraps every editor plugin. An edit is an `editEntityRecord` of the post,
	which adds an undo level and marks the post as changed; WordPress merges an
	edit of `meta` into the post's whole meta object, so an edit may name only
	the keys it changes. The value is null until the record has loaded. The
	value's type is the caller's claim about the REST API's JSON, so callers
	check each value they read.
**/
class EntityProp {
	public static inline function ofPost<T>(postType:PostTypeName, prop:String):Tuple2<Null<T>, T->Void> {
		return useEntityProp("postType", postType.toString(), prop);
	}
}
