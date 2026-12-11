package negative;

import negative.blocks.Card;
import wordpresshx.WordPress;

/** A block whose options are not written yet. */
final class BlocksDynamicWithoutOptions {
	public static final definition = WordPress.plugin({
		blocks: [Blocks.dynamicBlock(Card)]
	});
}
