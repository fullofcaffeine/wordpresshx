package fixture.reads;

/** How far a task is: a closed set. */
enum abstract Stage(String) {
	final Planned = "planned";
	final Started = "started";
	final Finished = "finished";
}
