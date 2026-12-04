package negative;

/**
	Compiled with a planned answer of Array<String>
	(wordpress-hx-private-responses): a rewritten plan that changes what the
	REST adapter checks. The adapter would refuse every correct answer.
**/
final class PrivateResponseChanged {
	public static function all():Array<{final id:Int; final title:String;}> {
		return [{id: 1, title: "Todo"}];
	}
}
