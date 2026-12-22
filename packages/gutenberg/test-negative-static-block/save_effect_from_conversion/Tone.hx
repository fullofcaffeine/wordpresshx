abstract Tone(String) to String {
	function new(value:String) {
		this = value;
	}

	@:from static function fromText(text:String):Tone {
		return new Tone(Math.random() > 0.5 ? text : "plain");
	}
}
