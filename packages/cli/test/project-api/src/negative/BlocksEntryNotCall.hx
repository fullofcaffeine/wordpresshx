package negative;

import wordpresshx.WordPress;

/** Each blocks entry is one Blocks call written in place. */
final class BlocksEntryNotCall {
	static final banner = null;
	public static final definition = WordPress.plugin({
		blocks: [banner]
	});
}
