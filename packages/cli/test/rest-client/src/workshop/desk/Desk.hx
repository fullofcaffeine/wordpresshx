package workshop.desk;

enum abstract Level(String) {
	final Beginner = "beginner";
	final Advanced = "advanced";
}

enum abstract Stars(Int) {
	final One = 1;
	final Two = 2;
}

typedef Workshop = {
	final id:Int;
	final title:String;
	final level:Level;
	final online:Bool;
}

typedef SessionFilter = {
	final from:String;
	final ?level:Level;
	@:default(1) final page:Int;
	@:default("any */ all") final room:String;
}

typedef Session = {
	final day:String;
	final free:Int;
	final stars:Stars;
	final host:{final name:String;};
}

typedef NewBooking = {
	final name:String;
	final places:Int;
	final ?note:String;
}

typedef Booking = {
	final workshop:Int;
	final name:String;
	final places:Int;
	final note:String;
}

typedef StoredFile = {
	final path:String;

	/** In a JavaScript literal, this name would set the prototype. */
	final __proto__:String;
}

final class Desk {
	public static function sessions(id:Int, query:SessionFilter):Array<Session> {
		return id == 7 ? [
			{
				day: query.from,
				free: query.page,
				stars: Two,
				host: {name: query.level == Advanced ? "Ada" : "Bo"}
			}
		] : [];
	}

	public static function book(id:Int, body:NewBooking):Booking {
		return {
			workshop: id,
			name: body.name,
			places: body.places,
			note: body.note ?? "none"
		};
	}

	public static function find(id:Int):Null<Workshop> {
		return id == 7 ? {
			id: 7,
			title: "Fish &amp; Chips",
			level: Beginner,
			online: false
		} : null;
	}

	public static function findBySlug(slug:String):Null<Workshop> {
		return slug == "fish-and-chips" ? find(7) : null;
	}

	public static function file(path:String):StoredFile {
		return {path: path, __proto__: "plain"};
	}
}
