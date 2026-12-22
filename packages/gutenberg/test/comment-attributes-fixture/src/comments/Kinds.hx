package comments;

import comments.Tone;

/**
	One attribute of each type that a block comment can hold, and one read
	from the HTML. No case of test/expected/comment-attributes.json stores a
	default, so a default in a result means the read fell back to it.
**/
@:structInit final class Kinds {
	public final title = "untitled";
	public final count = 3;
	public final offset = -2147483648;
	public final ratio = 0.5;
	public final open = false;
	public final tone = Tone.Info;
	public final mood = Mood.Calm;
	public final tones:Array<Tone> = [];
	public final tags = ["none"];
	public final sizes = [1];
	public final weights = [0.5];
	public final flags = [false];

	@:wpSource(wordpress.hx.gutenberg.block.AttributeSource.Text)
	@:wpSelector(".kinds__note")
	public final note = "";
}

/** An enum that other modules cannot name, but whose attribute they can read. */
private enum Mood {
	@:wpValue("calm") Calm;
	@:wpValue("loud") Loud;
}
