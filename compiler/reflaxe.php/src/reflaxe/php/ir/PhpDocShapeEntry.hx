package reflaxe.php.ir;

/** One key of a PHPDoc array shape and the type of the value under it. **/
typedef PhpDocShapeEntry = {
	final key:PhpIdentifier;
	final type:PhpDocType;
}
