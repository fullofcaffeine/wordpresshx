package reflaxe.php.ir;

/** Closed PHPDoc type syntax for PHP 7.4 signatures that need richer analysis types. */
class PhpDocType {
	final kind:PhpDocTypeKind;

	private function new(kind:PhpDocTypeKind) {
		this.kind = kind;
	}

	public static function mixed():PhpDocType {
		return new PhpDocType(PhpDocMixed);
	}

	public static function integer():PhpDocType {
		return new PhpDocType(PhpDocInt);
	}

	public static function string():PhpDocType {
		return new PhpDocType(PhpDocString);
	}

	public static function boolean():PhpDocType {
		return new PhpDocType(PhpDocBool);
	}

	public static function named(name:PhpQualifiedName):PhpDocType {
		if (name == null) {
			throw "PHPDoc named type requires a qualified name";
		}
		return new PhpDocType(PhpDocNamed(name));
	}

	public static function array(key:PhpDocType, value:PhpDocType):PhpDocType {
		if (key == null || value == null) {
			throw "PHPDoc array type requires key and value types";
		}
		switch key.kind {
			case PhpDocInt | PhpDocString:
			case _:
				throw "PHPDoc array keys must be int or string";
		}
		return new PhpDocType(PhpDocArray(key, value));
	}

	/**
		An array shape, `array{key: type, ...}`: an array with exactly these
		string keys and a value of the given type under each. Keys are
		written in name order, so the rendered type does not depend on the
		order of the entries.
	**/
	public static function shape(entries:Array<PhpDocShapeEntry>):PhpDocType {
		if (entries == null || entries.length == 0) {
			throw "PHPDoc array shape requires at least one entry";
		}
		for (entry in entries) {
			if (entry == null || entry.key == null || entry.type == null) {
				throw "PHPDoc array shape entries require a key and a type";
			}
		}
		final values = entries.copy();
		values.sort((left, right) -> compareText(left.key.value, right.key.value));
		var previous:Null<String> = null;
		for (entry in values) {
			if (entry.key.value == previous) {
				throw "PHPDoc array shape keys must be unique";
			}
			previous = entry.key.value;
		}
		return new PhpDocType(PhpDocShape(values));
	}

	public static function union(types:Array<PhpDocType>):PhpDocType {
		if (types == null || types.length < 2) {
			throw "PHPDoc union requires at least two types";
		}
		final values = types.copy();
		values.sort((left, right) -> compareText(left.render(), right.render()));
		var previous:Null<String> = null;
		for (value in values) {
			if (value == null) {
				throw "PHPDoc union cannot contain null";
			}
			switch value.kind {
				case PhpDocUnion(_):
					throw "Nested PHPDoc unions are not admitted";
				case _:
			}
			final rendered = value.render();
			if (rendered == previous) {
				throw "PHPDoc union types must be unique";
			}
			previous = rendered;
		}
		return new PhpDocType(PhpDocUnion(values));
	}

	public function render():String {
		return switch kind {
			case PhpDocMixed: "mixed";
			case PhpDocInt: "int";
			case PhpDocString: "string";
			case PhpDocBool: "bool";
			case PhpDocNamed(name): name.toString();
			case PhpDocArray(key, value): "array<" + key.render() + ", " + value.render() + ">";
			case PhpDocShape(entries): "array{" + entries.map(entry -> entry.key.value + ": " + entry.type.render()).join(", ") + "}";
			case PhpDocUnion(types): types.map(type -> type.render()).join("|");
		};
	}

	static function compareText(left:String, right:String):Int {
		return left < right ? -1 : left > right ? 1 : 0;
	}
}

private enum PhpDocTypeKind {
	PhpDocMixed;
	PhpDocInt;
	PhpDocString;
	PhpDocBool;
	PhpDocNamed(name:PhpQualifiedName);
	PhpDocArray(key:PhpDocType, value:PhpDocType);
	PhpDocShape(entries:Array<PhpDocShapeEntry>);
	PhpDocUnion(types:Array<PhpDocType>);
}
