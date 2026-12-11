package negative;

import wordpresshx.WordPress;

/** A block entry that has no arguments yet. */
final class BlocksWithoutArguments {
	public static final definition = WordPress.plugin({
		blocks: [Blocks.dynamicBlock()]
	});
}
