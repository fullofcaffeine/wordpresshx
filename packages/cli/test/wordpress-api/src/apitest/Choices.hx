package apitest;

import wordpresshx.api.PostOf;
import wordpresshx.api.Posts;

/**
	Reads and filters by closed sets, once per case, in a fixed order. The
	Driver calls it after `Lists`; test-wordpress-api.py holds the lines and
	the WordPress calls, written by hand.
**/
final class Choices {
	public static function run():Void {
		show("level read", Posts.list(Loan));
		show("level low", Posts.list(Loan, {meta: {level: Low}}));
		show("level high", Posts.list(Loan, {meta: {level: High}}));
		final none:Null<Level> = null;
		show("level null", Posts.list(Loan, {meta: {level: none}}));
		show("the only kind", Posts.list(Loan, {meta: {kind: Book}}));
		final found = Posts.findWithoutPermissionCheck(Loan, {meta: {level: Low}});
		Sys.println("found by the default level: " + (found == null ? "null" : describe(found)));
	}

	static function show(label:String, loans:Array<PostOf<Loan>>):Void {
		Sys.println(label + ": " + [for (loan in loans) describe(loan)].join(", "));
	}

	static function describe(loan:PostOf<Loan>):String {
		final level = switch loan.meta.level {
			case Low: "Low";
			case Middle: "Middle";
			case High: "High";
		};
		final kind = switch loan.meta.kind {
			case Book: "Book";
		};
		return loan.id + " " + level + " " + kind;
	}
}
