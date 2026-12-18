package differential;

/**
	A post as a theme template reads it: text, a URL, and HTML that
	WordPress rendered. `link` and `content` are member-less abstracts over
	String (lib/), as `ValidatedUrl` and `BlockContent` are in the WordPress
	SDK, so reflaxe.php reads them as String fields of the record.
**/
typedef Entry = {
	final title:String;
	final link:Link;
	final content:Html;
}

/**
	Reads records whose fields are member-less abstracts over String, alone
	and in lists, the way a theme template reads the posts of the Loop: each
	value is written into text, compared, and measured.

	Trace prints when a value is computed, so the output also shows that PHP
	evaluates the fields of a record literal, abstracts among them, in the
	order Haxe does.
**/
class Main {
	public static function main():Void {
		Sys.println(Pages.entry({
			title: "First & last",
			link: Brand.link("https://example.test/first/"),
			content: Brand.html("<p>One &amp; two</p>")
		}));
		Sys.println(Pages.entry({
			title: "é🚀 Crêpe",
			link: Brand.link("/second?x=1&y=2"),
			content: Brand.html("")
		}));
		Sys.println(Pages.list([
			{
				title: "Soup",
				link: Brand.link("https://example.test/soup/"),
				content: Brand.html("<p>Hot</p>")
			},
			{
				title: "Roast <beef> & 'jus' \"$x\" \\",
				link: Brand.link("https://example.test/soup/"),
				content: Brand.html("<figure>🚀</figure>")
			},
			{
				title: "Empty",
				link: Brand.link(""),
				content: Brand.html("")
			}
		]));
		Sys.println(Pages.list([]));
		Sys.println(Pages.sameLinks([
			{
				title: "A",
				link: Brand.link("/a"),
				content: Brand.html("x")
			},
			{
				title: "B",
				link: Brand.link("/b"),
				content: Brand.html("x")
			},
			{
				title: "A again",
				link: Brand.link("/a"),
				content: Brand.html("y")
			}
		]));
		Sys.println(Pages.entry({
			content: Brand.html(Trace.mark("content")),
			title: Trace.mark("title"),
			link: Brand.link(Trace.mark("/link"))
		}));
	}
}

class Pages {
	/** Each field written into text: the URL in an attribute, the HTML as it is, and the HTML's length through the String it is at run time. **/
	public static function entry(entry:Entry):String {
		final html:String = "" + entry.content;
		return "<a href=\"" + entry.link + "\">" + entry.title + "</a>" + html + " (" + Std.string(html.length) + ")";
	}

	/** A list of such records, read in a comprehension; an empty list gives its own text. **/
	public static function list(entries:Array<Entry>):String {
		return entries.length == 0 ? "<p>No posts</p>" : "<ul>" + [
			for (entry in entries)
				"<li><a href=\""
				+ entry.link
				+ "\">"
				+ entry.title
				+ "</a>"
				+ (entry.content == Brand.html("") ? "(empty)" : "" + entry.content)
				+ "</li>"].join("") + "</ul>";
	}

	/** Compares the abstract fields of two records, the outer one captured by the inner comprehension. **/
	public static function sameLinks(entries:Array<Entry>):String {
		return [
			for (left in entries)
				left.title + "~" + [for (right in entries) (left.link == right.link ? right.title : "-")].join(",")
		].join(" ");
	}
}

class Trace {
	public static function mark(label:String):String {
		Sys.println("mark " + label);
		return label;
	}
}
