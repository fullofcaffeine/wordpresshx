package differential;

/**
	A URL that a library checked, declared outside the source root as a
	library would declare it. Like the WordPress SDK's `ValidatedUrl`, it is
	an abstract over `String` with no members and no conversion from or to
	`String`: only `Brand.link` makes one, and at run time it is the string
	itself.
**/
abstract Link(String) {}
