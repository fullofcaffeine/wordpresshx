package quiet.press;

import quiet.press.markup.Remark;
import wordpresshx.CoreHooks;
import wordpresshx.WordPress;

/**
	The companion plugin of the theme Quiet Press, with the theme's slug, its
	Haxe package and a class of the same name, `Reading`, that has other
	functions. Neither declaration names a PHP namespace.
**/
final class Site {
	public static final definition = WordPress.plugin({
		hooks: [Hook.filter(CoreHooks.commentText, Remark.render)]
	});
}
