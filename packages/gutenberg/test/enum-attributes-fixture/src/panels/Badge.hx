package panels;

/** A small block that a panel becomes, and several of which become one panel. */
@:structInit final class Badge {
	public final tone = Tone.Info;
	public final marks:Array<Mark> = [];
	public final label = "Badge";
}
