package differential;

/** A closed enum abstract over String: each value is one of its constants. **/
enum abstract Status(String) {
	final Published = "publish";
	final Draft = "draft";
	final Hidden = "hidden";

	public inline function toString():String {
		return this;
	}
}

/** A closed enum abstract over Int, with a negative constant. **/
enum abstract Level(Int) {
	final Low = -1;
	final Normal = 0;
	final High = 2;

	public inline function toInt():Int {
		return this;
	}
}

/** A record with an enum field, as a list item. **/
typedef Entry = {
	final id:Int;
	final title:String;
	final status:Status;
	final pinned:Bool;
}

typedef Task = {
	final name:String;
	final level:Level;
}

/** A record whose enum field's abstract comes from outside the source root (lib/). **/
typedef Notice = {
	final text:String;
	final audience:Visibility;
}

/** A record class whose fields have defaults, in a list. **/
@:structInit final class Tag {
	public final label:String = "";
	public final weight:Int = 1;
}

/**
	Builds text from lists of records the way a server template does: each
	function takes one typed list and reads each record's fields, compares
	enum fields with their constants, and converts them to their values.

	Trace prints when a value is computed, so the output also shows that
	PHP evaluates the items of a list literal in the order Haxe does.
**/
class Main {
	public static function main():Void {
		Sys.println(Lists.titles([
			{
				id: 1,
				title: "Soup",
				status: Published,
				pinned: true
			},
			{
				id: 2,
				title: "Roast <beef> & 'jus' \"$x\" \\",
				status: Draft,
				pinned: false
			},
			{
				id: 3,
				title: "é🚀 Crêpe",
				status: Hidden,
				pinned: false
			}
		]));
		Sys.println(Lists.titles([]));
		Sys.println(Lists.counted("Menu", [
			{
				id: 4,
				title: "Tea",
				status: Published,
				pinned: false
			},
			{
				id: 5,
				title: "Cake",
				status: Draft,
				pinned: true
			}
		]));
		Sys.println(Lists.counted("Nothing", []));
		Sys.println(Lists.forwarded([
			{
				id: 6,
				title: "Stew",
				status: Draft,
				pinned: true
			}
		]));
		Sys.println(Lists.grid([
			{
				id: 7,
				title: "A",
				status: Published,
				pinned: false
			},
			{
				id: 8,
				title: "B",
				status: Hidden,
				pinned: true
			}
		], ["x", "y & z"]));
		Sys.println(Lists.pairs([
			{
				id: 9,
				title: "Left",
				status: Draft,
				pinned: false
			},
			{
				id: 10,
				title: "Right",
				status: Draft,
				pinned: false
			},
			{
				id: 11,
				title: "Other",
				status: Published,
				pinned: false
			}
		]));
		Sys.println(Lists.rebuilt([
			{
				id: 12,
				title: "Pie",
				status: Published,
				pinned: false
			},
			{
				id: 13,
				title: "Jam",
				status: Hidden,
				pinned: true
			}
		]));
		Sys.println(Lists.levels([
			{name: "low", level: Low},
			{name: "normal", level: Normal},
			{name: "high", level: High}
		]));
		Sys.println(Lists.tags([{label: "hot"}, {label: "quick", weight: 3}, {weight: -2}]));
		Sys.println(Lists.notices([{text: "Open", audience: Everyone}, {text: "Closed", audience: Members}]));
		Sys.println(Lists.titles([
			{
				id: Trace.count(14),
				title: Trace.mark("first"),
				status: Published,
				pinned: Trace.flag(true)
			},
			{
				id: Trace.count(15),
				title: Trace.mark("second"),
				status: Draft,
				pinned: Trace.flag(false)
			}
		]));
	}
}

class Lists {
	/** Reads every field of each record and compares the enum field with a constant on either side. **/
	public static function titles(entries:Array<Entry>):String {
		return "<ul>" + [
			for (entry in entries)
				"<li data-id=\""
				+ Std.string(entry.id)
				+ "\">"
				+ entry.title
				+ (entry.status == Draft ? " (draft)" : "")
				+ (Hidden != entry.status ? "" : " (hidden)")
				+ (entry.status != Published ? "" : " [" + entry.status.toString() + "]")
				+ (entry.pinned ? " *" : "")
				+ "</li>"].join("") + "</ul>";
	}

	/** The number of records, beside a String parameter. **/
	public static function counted(heading:String, entries:Array<Entry>):String {
		return heading + ": " + Std.string(entries.length) + (entries.length == 0 ? " (empty)" : "") + " " + Lists.titles(entries);
	}

	/** Passes the list on unchanged. **/
	public static function forwarded(entries:Array<Entry>):String {
		return "forwarded " + Lists.titles(entries);
	}

	/** A comprehension inside another, whose text reads the outer record and the inner String. **/
	public static function grid(entries:Array<Entry>, columns:Array<String>):String {
		return [
			for (entry in entries)
				entry.title + "=" + [for (column in columns) column + ":" + entry.status.toString()].join("|")
		].join("; ");
	}

	/** Compares the enum fields of two records, the outer one captured by the inner comprehension. **/
	public static function pairs(entries:Array<Entry>):String {
		return [
			for (left in entries)
				left.title + "~" + [for (right in entries) (left.status == right.status ? right.title : "-")].join(",")
		].join(" ");
	}

	/** Builds a record from each item's fields, its enum field among them, and passes it on. **/
	public static function rebuilt(entries:Array<Entry>):String {
		return [
			for (entry in entries)
				Lists.single({
					id: entry.id + 100,
					title: entry.title + " again",
					status: entry.status,
					pinned: !entry.pinned
				})
		].join(" ");
	}

	public static function single(entry:Entry):String {
		return Std.string(entry.id) + ":" + entry.title + ":" + entry.status.toString() + (entry.pinned ? ":pinned" : "")
			+ (entry.status == Hidden ? ":hidden" : "");
	}

	/** An enum over Int: compared with its constants and converted to its Int value. **/
	public static function levels(tasks:Array<Task>):String {
		return [
			for (task in tasks)
				task.name
				+ "="
				+ Std.string(task.level.toInt())
				+ (task.level == High ? "!" : "")
				+ (task.level != Low ? "" : "?")].join(",");
	}

	/** An enum abstract declared outside the source root. **/
	public static function notices(notices:Array<Notice>):String {
		return [
			for (notice in notices)
				notice.text + (notice.audience == Members ? " (members)" : "") + " for " + notice.audience.toString()
		].join("; ");
	}

	/** A list of record classes: omitted fields take their initializers. **/
	public static function tags(tags:Array<Tag>):String {
		return [for (tag in tags) "[" + tag.label + " " + Std.string(tag.weight) + "]"].join("");
	}
}

class Trace {
	public static function mark(label:String):String {
		Sys.println("mark " + label);
		return label;
	}

	public static function count(value:Int):Int {
		Sys.println("count " + Std.string(value));
		return value;
	}

	public static function flag(value:Bool):Bool {
		Sys.println(value ? "flag true" : "flag false");
		return value;
	}
}
