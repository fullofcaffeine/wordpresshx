final class Counted {
	public static var made = 0;

	public final label:String;

	public function new(label:String) {
		made++;
		this.label = label;
	}
}
