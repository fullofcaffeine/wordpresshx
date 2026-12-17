package negative.content;

/** Two post meta fields with one key. */
@:structInit final class TwiceKeyTask {
	@:key("due") public final due = "";
	@:key("due") public final deadline = "";
}
