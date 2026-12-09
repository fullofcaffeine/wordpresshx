package differential;

/**
	A closed enum abstract declared outside the source root, as a library
	would declare it: reflaxe.php reads its constants and compiles no class
	for it.
**/
enum abstract Visibility(String) {
	final Everyone = "everyone";
	final Members = "members";

	public inline function toString():String {
		return this;
	}
}
