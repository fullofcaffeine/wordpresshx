#if macro
import haxe.io.Bytes;
import sys.io.File;
import wordpress.hx.output.Url;
#end

/**
	Prints, for each URL of a file of lines `u<hex of the URL>`, `kept` when
	`Url.literal` admits it and `rejected` otherwise, in the order of the
	file. packages/cli/scripts/test-project-api.py and
	scripts/scaffold/test-theme-url-rule.py run it as an initialization
	macro and require the verdicts that they wrote by hand for the run-time
	rule: `Url.literal` has the same rule.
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
