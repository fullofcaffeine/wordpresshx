abstract Level(Int) from Int {
	public static var names = ["low", "high"];

	@:to function toText():String {
		return names[this];
	}
}
