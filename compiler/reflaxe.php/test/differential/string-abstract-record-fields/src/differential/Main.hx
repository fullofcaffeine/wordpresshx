package differential;

/**
	An entry as a template reads it: text, a checked URL, and HTML that a
	library rendered. `link` has no members and `content` has an inline
	query. Both fields are strings in the PHP record.
**/
typedef Entry = {
	final title:String;
	final link:Link;
	final content:Html;
}

/**
	A record class with the same kind of field: reflaxe.php reads it like a
	record, so a `Link` field is a String field there too.
**/
@:structInit final class Card {
	public final title:String;
	public final link:Link;
}

/**
	Reads records whose fields are abstracts over String, alone
	and in lists, the way a theme template reads the posts of the Loop: each
	value is written into text, compared, and measured.

	Trace prints when a value is computed, so the output also shows that PHP
	evaluates the fields of a record literal, abstracts among them, in the
	order Haxe does.
**/
class Main {
	static function render(content:Html):String {
		return content.isEmpty() ? "empty" : "filled";
	}

	static function preview(entry:Entry):String {
		return entry.content.size() == 0 ? entry.title : render(entry.content);
	}

	public static function main():Void {
		Sys.println(render(Brand.html("")));
		Sys.println(render(Brand.html("0")));
		Sys.println(preview({title: "fallback", link: Brand.link("/"), content: Brand.html("")}));
		Sys.println(preview({title: "fallback", link: Brand.link("/"), content: Brand.html(" ")}));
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
		Sys.println(Pages.card({title: "Card <one>", link: Brand.link("/card?a=1&b=2")}));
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
				"<li>"
				+ Pages.anchor(entry.link, entry.title)
				+ (entry.content == Brand.html("") ? "(empty)" : "" + entry.content)
				+ "</li>"].join("") + "</ul>";
	}

	/** One field passed on alone, as a template passes a post's link to a smaller helper. **/
	public static function anchor(link:Link, text:String):String {
		return "<a href=\"" + link + "\">" + text + "</a>";
	}

	/** A record class's abstract field, read and passed on alone. **/
	public static function card(card:Card):String {
		return "<p>" + card.title + " " + Pages.anchor(card.link, "open") + "</p>";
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
