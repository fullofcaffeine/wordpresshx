#if macro
import haxe.io.Bytes;
import sys.io.File;
import wordpress.hx.output.Url;
#end

/**
	Prints, for each URL of a file of lines `u<hex of the URL>`, `kept` when
	`Url.literal` admits it and `rejected` otherwise, in the order of the
	file. scripts/scaffold/test-theme-url-rule.py runs it as an
	initialization macro and compares the result with the generated theme
	reader's PHP check and with a list written by hand.
**/
class UrlRuleProbe {
	#if macro
	public static function run(path:String):Void {
		for (line in File.getContent(path).split("\n")) {
			if (line.length == 0) {
				continue;
			}
			final url = Bytes.ofHex(line.substr(1)).toString();
			Sys.println(Url.literalRejection(url) == null ? "kept" : "rejected");
		}
	}
	#end
}
