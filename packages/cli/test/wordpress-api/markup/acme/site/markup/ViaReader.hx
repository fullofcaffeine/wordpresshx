package acme.site.markup;

/** A markup-package function that reaches the API through other project code. */
final class ViaReader {
	public static function title(postId:Int):String {
		return acme.site.Reader.title(postId);
	}
}
