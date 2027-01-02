package task.panel;

/** Both fields need `manage_options`. Only the adopted key also appears in the Custom Fields box. */
@:structInit final class Review {
	public final score = 0;
	@:key("review_votes") public final votes = 0;
}
