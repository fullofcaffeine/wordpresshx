package panels;

/** A panel with an enum attribute and a list of enum values. */
@:structInit final class Panel {
	public final tone = Tone.Info;
	public final marks:Array<Mark> = [Mark.Dot];
	public final title = "Panel";
}
