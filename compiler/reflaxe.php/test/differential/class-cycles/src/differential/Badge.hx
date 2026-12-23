package differential;

/** An object whose method calls a class that makes such objects. **/
final class Badge {
	final label:String;

	public function new(label:String) {
		this.label = label;
	}

	public function text(count:Int):String {
		return count <= 0 ? this.label : BadgeMaker.next(this.label, count);
	}
}
