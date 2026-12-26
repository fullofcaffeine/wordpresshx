package negative;

import wordpresshx.WordPress;

/** A path starts at the project root: another machine has other folders. */
final class ExternPhpAbsolute {
	public static final definition = WordPress.plugin({
		externPhp: ["/srv/old-shop/old-shop.php"]
	});
}
