package shop;

/** A ticket, whose meta keys are written with `@:key`, as a slug that starts with a digit gives none that WordPress takes. */
@:structInit final class Ticket {
	@:key("fa_due") public final due = "";
	@:key("new") public final fresh = false;
	@:key("fa_count") public final count = 0;
}
