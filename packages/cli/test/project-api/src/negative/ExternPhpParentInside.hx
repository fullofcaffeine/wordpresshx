package negative;

import wordpresshx.WordPress;

/** `../` leads out of the project only at the start of a path. */
final class ExternPhpParentInside {
	public static final definition = WordPress.plugin({
		externPhp: ["stubs/../../old-shop.php"]
	});
}
