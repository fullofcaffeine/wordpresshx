package negative.blocks;

enum Tone {
	Info;
	@:wpValue("warn") Warning;
}

/** The server gets a word, and a Haxe enum value is an object. */
@:structInit final class EnumFieldCard {
	public final tone = Tone.Info;
}
