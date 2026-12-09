package negative.blocks;

/** The editor writes only public fields to block.json, so the adapter would miss a private one. */
@:structInit final class PrivateFieldCard {
	public final title = "";

	final secret = "";
}
