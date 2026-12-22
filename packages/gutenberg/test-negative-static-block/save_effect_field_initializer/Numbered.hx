/** A field initializer runs in the constructor, after typing. */
final class Numbered {
	static var issued = 0;

	public final id:Int = ++issued;

	public function new() {}
}
