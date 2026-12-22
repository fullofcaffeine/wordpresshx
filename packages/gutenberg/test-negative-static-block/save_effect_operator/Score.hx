abstract Score(Int) from Int to Int {
	public static var additions = 0;

	@:op(A + B) static function add(left:Score, right:Score):Score {
		additions++;
		return (left : Int) + (right : Int);
	}
}
