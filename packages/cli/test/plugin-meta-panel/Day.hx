package task.panel;

/** When a chore may be done. WordPress stores the word, and people read the label. */
enum abstract Day(String) {
	final AnyDay = "any";
	final Workday = "workday";
	@:label("Weekend only") final Weekend = "weekend";
}
