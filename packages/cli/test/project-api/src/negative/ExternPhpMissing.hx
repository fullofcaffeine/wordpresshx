package negative;

import wordpresshx.WordPress;

/** The file exists. */
final class ExternPhpMissing {
	public static final definition = WordPress.plugin({
		externPhp: ["../missing-shop/old-shop.php"]
	});
}
