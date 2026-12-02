package differential;

/**
	Private members that Haxe lets other code call.

	Haxe checks access when it compiles: a private static main is a valid entry
	point, and @:allow or @:access lets another class call a private member.
	PHP checks visibility again when the code runs, so reflaxe.php must not emit
	these members as PHP private, or the PHP run stops with "Call to private
	method".
**/
@:access(differential.Ledger)
class Main {
	static function main():Void {
		Sys.println("private static main runs");
		Sys.println(Vault.allowedSecret("@:allow"));
		Sys.println(Ledger.accessedTotal("@:access"));
		final account = new Account("Ada");
		Sys.println(account.owner);
		Sys.println(account.describe("account of "));
	}
}

class Vault {
	@:allow(differential.Main)
	static function allowedSecret(meta:String):String {
		return meta + " opens a private static method to Main";
	}
}

class Ledger {
	static function accessedTotal(meta:String):String {
		return meta + " opens a private static method to Main";
	}
}

@:allow(differential.Main)
class Account {
	final owner:String;

	public function new(owner:String) {
		this.owner = owner;
	}

	public function describe(prefix:String):String {
		return prefix + owner;
	}
}
