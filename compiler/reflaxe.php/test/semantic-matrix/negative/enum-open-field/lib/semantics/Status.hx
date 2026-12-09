package semantics;

/** A library enum abstract that converts from String, outside the source root. **/
enum abstract Status(String) from String {
	final Draft = "draft";
}
