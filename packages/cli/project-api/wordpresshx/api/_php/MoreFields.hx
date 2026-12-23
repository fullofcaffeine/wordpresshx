package wordpresshx.api._php;

#if php
import php.NativeAssocArray;
import wordpresshx.api.PostRefusal;
import wordpresshx.api._php.Native;
import wordpresshx.api._php.PhpPostField;
import wordpresshx.api._php.PhpTypedReads;
#end

/** A field that only some plugins write, whose code a plugin has only when it writes one. */
typedef MoreField = #if php PhpPostField #else {} #end;

/**
	The fields of a write that `PostValues` does not name, together. It is a
	record of functions, and not a class, so that `PhpTypedWrites` can call
	them and a plugin that writes no such field is without their code.
**/
typedef MoreFields = {
	#if php
	/** Whether one of them is a column of the post. */
	final saved:Bool;

	/** Whether one of them is the date. */
	final dates:Bool;

	/** Why they may not be written: the rights of all of them, before what is wrong with one. */
	final refusal:PostWrite->Null<PostRefusal>;

	/** The arguments of `wp_insert_post` with those of the fields. */
	final fill:NativeAssocArray<QueryArg>->NativeAssocArray<QueryArg>;

	/** Write what is no column; null when WordPress holds it, else what `PostFailure.code` says. */
	final store:Int->Null<String>;

	/** Whether the post, read again, has them. */
	final held:PostRow->Bool;
	#end
}
