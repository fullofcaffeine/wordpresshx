package negative;

import wordpresshx.WordPress;

/** Each path is written out, so that wphx can read the file. */
final class ExternPhpNotLiteral {
	static inline final FILE = "../old-shop/old-shop.php";

	public static final definition = WordPress.plugin({
		externPhp: [ExternPhpNotLiteral.FILE]
	});
}
