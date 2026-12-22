package panels;

/** A tone, which WordPress stores as its `@:wpValue` string; no string equals its constructor's name. */
enum Tone {
	@:wpValue("tone-info") Info;
	@:wpValue("tone-warning") Warning;
	@:wpValue("tone-danger") Danger;
}
