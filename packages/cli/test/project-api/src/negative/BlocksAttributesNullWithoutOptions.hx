package negative;

import wordpresshx.WordPress;

/** A block entry with `null` in place of its attributes class, and no options yet. */
final class BlocksAttributesNullWithoutOptions {
	public static final definition = WordPress.plugin({
		blocks: [Blocks.staticBlock(null)]
	});
}
