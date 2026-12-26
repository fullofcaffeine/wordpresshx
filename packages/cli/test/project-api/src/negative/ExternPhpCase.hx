package negative;

import wordpresshx.WordPress;

/** The file is named as it is on disk. */
final class ExternPhpCase {
	public static final definition = WordPress.plugin({
		externPhp: ["../project-api/assets/Old-Shop.php"]
	});
}
