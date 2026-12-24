package apitest;

/** How long a loan may last: a closed set. */
enum abstract Level(String) {
	final Low = "low";
	final Middle = "middle";
	final High = "high";
}
