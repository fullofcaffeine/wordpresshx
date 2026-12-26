package corner.shop;

final class OffersTest {
	public static function reducedTakesWholeCents():Void {
		equal(405, Offers.reduced(450, 10));
		equal(302, Offers.reduced(450, 33));
		equal(450, Offers.reduced(450, 0));
	}

	public static function percentStaysSensible():Void {
		equal(0, Offers.sensiblePercent(-5));
		equal(90, Offers.sensiblePercent(100));
	}

	static function equal(expected:Int, actual:Int):Void {
		if (expected != actual) {
			throw new haxe.Exception('expected $expected, got $actual');
		}
	}
}
