package negative.blocks;

enum abstract Tone(String) {
	final Info = "info";
	final Warning = "warning";
}

/** Enum attributes have no wire mapping yet (wordpresshx-khj.1.27). */
@:structInit final class EnumFieldCard {
	public final tone = Tone.Info;
}
