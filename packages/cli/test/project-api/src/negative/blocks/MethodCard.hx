package negative.blocks;

/** In the editor the attributes are a plain object, which has no methods. */
@:structInit final class MethodCard {
	public final title = "";

	public function shout():String {
		return title + "!";
	}
}
