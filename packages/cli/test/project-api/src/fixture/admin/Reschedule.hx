package fixture.admin;

import wordpresshx.api.PostOf;

/** One form of the task review: a field of each type that a form sends. */
@:structInit final class Reschedule {
	public final task:PostOf<Task>;
	public final dueDate:String;
	public final hours:Int;
	public final notify:Bool;
}
