package fixture.admin;

/** One form of the task review: a field of each type that a form sends. */
@:structInit final class Reschedule {
	public final task:Int;
	public final dueDate:String;
	public final notify:Bool;
}
