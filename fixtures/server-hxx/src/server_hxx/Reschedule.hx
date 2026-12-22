package server_hxx;

/** The values that the form of `TodoForm` sends. */
@:structInit final class Reschedule {
	public final todo:Int;
	public final due:String;
	public final notify:Bool;
}
