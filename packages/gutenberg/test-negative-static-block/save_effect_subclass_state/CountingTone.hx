class CountingTone extends Tone {
	var count = 0;

	public function new() {
		super();
	}

	override public function label():String {
		return "seen " + count;
	}

	override public function bump():Void {
		count++;
	}
}
