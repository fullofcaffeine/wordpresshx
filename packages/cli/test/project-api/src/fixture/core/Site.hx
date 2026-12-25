package fixture.core;

import wordpresshx.CoreHooks;
import wordpresshx.WordPress;

/**
	Positive tracer for generated WordPress 7.0 contracts: a String filter, an
	action whose callback takes the first of its three arguments, an Int
	filter, a filter with a Bool value and an Int argument, an action that
	passes only an object without a Haxe type, the reviewed `the_title`
	through its CoreHooks alias, and an action whose callback takes the post
	that it passes.
**/
final class Site {
	public static final definition = WordPress.plugin({
		hooks: [
			Hook.filter(CoreHooks.theContent, Pages.addFooter),
			Hook.action(CoreHooks.savePost, Pages.rememberSave, Priority.Late),
			Hook.filter(CoreHooks.excerptLength, Pages.shorterExcerpt),
			Hook.filter(CoreHooks.commentsOpen, Pages.closeComments),
			Hook.action(CoreHooks.preGetPosts, Pages.countQuery),
			Hook.filter(CoreHooks.theTitle, Pages.markTitle),
			Hook.action(CoreHooks.transitionPostStatus, Pages.noteStatus)
		]
	});
}
