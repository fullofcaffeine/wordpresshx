package differential;

/**
	HTML that a library rendered, declared outside the source root. Like the
	WordPress SDK's `BlockContent`, it is an abstract over `String` with no
	members and no conversion from or to `String`: only `Brand.html` makes
	one, and at run time it is the string itself.
**/
abstract Html(String) {}
