package differential;

/**
	The functions of Haxe's standard library that helper code calls. `Helpers`
	holds helpers that a theme or plugin would have, and `expected` their PHP,
	reviewed by hand. The other classes go through the edge cases of each
	function: places outside a list or text, texts with characters of more
	than one byte, and numbers at the ends of Int. The semantic-matrix
	negatives `library-*` hold the uses that would do something else in PHP.
**/
final class Main {
	public static function main():Void {
		Helpers.show();
		Lists.show();
		Reading.show();
		Sorting.show();
		Branches.show();
		Texts.show();
		Numbers.show();
	}
}
