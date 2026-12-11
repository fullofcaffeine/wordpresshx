package negative;

import negative.blocks.Note;
import wordpresshx.WordPress;

/** A static block whose options are not written yet. */
final class BlocksStaticWithoutOptions {
	public static final definition = WordPress.plugin({
		blocks: [Blocks.staticBlock(Note)]
	});
}
