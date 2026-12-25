package wordpress.hx.gutenberg.block._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import wordpress.hx.build._internal.ClosedSet;
import wordpress.hx.build._internal.JsonValue;
import wordpress.hx.gutenberg.block._internal.BlockInputs.fail;
import wordpress.hx.gutenberg.block._internal.BlockModel.BlockAttribute;

/** The type of an attribute that holds one of a fixed set of values, or of the items of an array attribute. */
enum ChoiceType {
	/** A Haxe `enum`: WordPress stores the `@:wpValue` string of a constructor. */
	Constructors(reference:Ref<EnumType>);

	/** An enum abstract over `String` (`ClosedSet`): a constant is the word that WordPress stores. */
	Words(set:Ref<AbstractType>);
}

/** The two sides of one enum's mapping, as array literals whose items at the same index belong together. */
typedef EnumMapping = {
	/** The strings that WordPress stores. */
	final wires:Expr;

	/** The constructors or constants, which Haxe code reads and writes. */
	final constructors:Expr;
}

/**
	Writes the code that turns an enum attribute's stored `@:wpValue` string
	into its constructor and back, from the one mapping that
	`BlockAttributeDeriver` derives (`enumNames`).

	WordPress keeps the string everywhere: in the editor's store, in the block
	comment, and in what it passes to `edit`, `save`, `migrate` and a
	transform. Haxe code holds a constructor, so each of those functions is
	registered with its attributes read by `reader`, and what `migrate` and a
	transform return is written by `writer`. `EditAttributes.set` and
	`Template.block` write single values with `stored`, and `isEligible` reads
	single values (`CommentAttributeReads`).

	A constant of an enum abstract is its word already, so it is written as it
	is. It is read as a constructor is: WordPress checks a word when it
	parses a post, but not one that a script writes into the editor's store,
	nor the items of an array.
**/
class EnumAttributeValues {
	/** The type that lists the values of an attribute of type `type`, or of the items of an array attribute; null for another type. */
	public static function choiceOf(type:Type):Null<ChoiceType> {
		return switch Context.follow(type) {
			case TInst(_.get() => {pack: [], name: "Array"}, [item]): singleChoice(item);
			case followed: singleChoice(followed);
		};
	}

	static function singleChoice(type:Type):Null<ChoiceType> {
		return switch Context.follow(type) {
			case TEnum(reference, _): Constructors(reference);
			case followed:
				final set = ClosedSet.of(followed);
				set == null ? null : Words(set);
		};
	}

	/** The names of the constructors or constants, in declaration order. */
	public static function names(choice:ChoiceType):Array<String> {
		return switch choice {
			case Constructors(reference): reference.get().names;
			case Words(set): [for (constant in ClosedSet.constants(set)) constant.name];
		};
	}

	/** Text for a fix: `one of its constructors, A and B`, or `an array of ...` for an array attribute; null for another attribute. */
	public static function choiceFix(type:Type):Null<String> {
		final choice = choiceOf(type);
		if (choice == null) {
			return null;
		}
		final noun = choice.match(Words(_)) ? "constants" : "constructors";
		return (isArray(type) ? "an array" : "one") + ' of its ${noun}, ${BlockVariations.listed(names(choice))}';
	}

	/** Whether Haxe code holds constructors where WordPress stores strings, so that a value is converted when it is written. */
	public static function isConverted(type:Type):Bool {
		final choice = choiceOf(type);
		return choice != null && choice.match(Constructors(_));
	}

	public static function isArray(type:Type):Bool {
		return Context.follow(type).match(TInst(_.get() => {pack: [], name: "Array"}, [_]));
	}

	public static function mapping(choice:ChoiceType, enumNames:Map<String, String>, position:Position):EnumMapping {
		final names = names(choice);
		return {
			wires: array([for (name in names) macro @:pos(position) $v{enumNames.get(name)}], position),
			constructors: array([for (name in names) constructor(choice, name, enumNames, position)], position)
		};
	}

	/** The attribute's default as Haxe code: a constructor or constant, or an array of them. */
	public static function defaultValue(attribute:BlockAttribute, choice:ChoiceType, position:Position):Expr {
		final single = (value:JsonValue) -> constructor(choice, defaultConstructor(attribute, value, position), attribute.enumNames, position);
		return switch attribute.defaultValue.value {
			case ArrayValue(values): array([for (value in values) single(value)], position);
			case value: single(value);
		};
	}

	/** Whether a function that takes these attributes needs them read by `reader`. */
	public static function has(attributes:Array<BlockAttribute>):Bool {
		return Lambda.exists(attributes, attribute -> choiceOf(attribute.fieldType) != null);
	}

	/**
		A function from the attributes that WordPress holds to the ones that
		Haxe code reads: a copy whose enum attributes are constructors. It has
		no type annotations, as the class may be private to another module, so
		it is written where its type is known. With `remembered`, for an edit
		view, the same attributes, and the same array in them, give the same
		result each time, as React compares the values that a hook depends on.
	**/
	public static function reader(attributes:Array<BlockAttribute>, remembered:Bool, position:Position):Expr {
		final lists:Array<Var> = [];
		final fields:Array<ObjectField> = [];
		for (attribute in attributes) {
			if (choiceOf(attribute.fieldType) == null) {
				continue;
			}
			if (remembered && isArray(attribute.fieldType)) {
				final list = "list" + lists.length;
				final read = CommentAttributeReads.reader(macro @:pos(position) comment, attribute, position);
				lists.push({
					name: list,
					type: null,
					isFinal: true,
					expr: macro @:pos(position) wordpress.hx.gutenberg.block._internal.CommentValues.rememberList($v{attribute.name}, comment -> $read)
				});
				fields.push({field: attribute.name, expr: macro @:pos(position) $i{list}(comment)});
			} else {
				fields.push({field: attribute.name, expr: CommentAttributeReads.reader(macro @:pos(position) comment, attribute, position)});
			}
		}
		if (fields.length == 0) {
			return macro @:pos(position) stored -> stored;
		}
		final update:Expr = {expr: EObjectDecl(fields), pos: position};
		final read = macro @:pos(position) stored -> {
			final comment = genes.ts.Unknown.fromBoundary(stored);
			wordpress.hx.gutenberg.block._internal.StoredAttributes.replace(stored, $update);
		};
		if (!remembered) {
			return read;
		}
		final result = macro @:pos(position) wordpress.hx.gutenberg.block._internal.StoredAttributes.remember($read);
		return lists.length == 0 ? result : {expr: EBlock([{expr: EVars(lists), pos: position}, result]), pos: position};
	}

	/** A function from the attributes that Haxe code made to the ones that WordPress stores: a copy whose enum attributes are their strings. */
	public static function writer(attributes:Array<BlockAttribute>, position:Position):Expr {
		final fields:Array<ObjectField> = [
			for (attribute in attributes) {
				final name = attribute.name;
				if (isConverted(attribute.fieldType)) {
					{
						field: name,
						expr: stored(macro @:pos(position) attributes.$name, attribute.fieldType, attribute.enumNames, position)
					};
				}
			}
		];
		if (fields.length == 0) {
			return macro @:pos(position) attributes -> attributes;
		}
		final update:Expr = {expr: EObjectDecl(fields), pos: position};
		return macro @:pos(position) attributes -> wordpress.hx.gutenberg.block._internal.StoredAttributes.replace(attributes, $update);
	}

	/**
		`map`, a migration or a transform's function, as WordPress calls it:
		from the stored attributes `source` to the stored attributes `target`.
		With `several`, it takes an array of them. A function whose attributes
		have no enum stays as it is.
	**/
	public static function mapped(map:Expr, source:Array<BlockAttribute>, target:Array<BlockAttribute>, several:Bool, position:Position):Expr {
		if (!has(source) && !has(target)) {
			return map;
		}
		final read = reader(source, false, position);
		final write = writer(target, position);
		return several ? macro @:pos(position) wordpress.hx.gutenberg.block._internal.StoredAttributes.mapAll($map, $read,
			$write) : macro @:pos(position) wordpress.hx.gutenberg.block._internal.StoredAttributes.map($map, $read, $write);
	}

	/**
		`value`, a constructor of the attribute type `type` or an array of
		them, as WordPress stores it. The constructors come first in the call,
		so that Haxe types `value` against their enum, without its path, which
		may be private to another module. A constant of an enum abstract
		stays as it is, typed as the enum abstract.
	**/
	public static function stored(value:Expr, type:Type, enumNames:Map<String, String>, position:Position):Expr {
		final choice = choiceOf(type);
		if (!isConverted(type)) {
			return {expr: ECheckType(value, TypeTools.toComplexType(type)), pos: position};
		}
		final sides = mapping(choice, enumNames, position);
		final name = isArray(type) ? "strings" : "string";
		return macro @:pos(position) wordpress.hx.gutenberg.block._internal.StoredAttributes.$name(${sides.wires}, ${sides.constructors}, $value);
	}

	/** The name of the constructor or constant whose stored string is the default `value`. */
	static function defaultConstructor(attribute:BlockAttribute, value:JsonValue, position:Position):String {
		for (name => wire in attribute.enumNames) {
			if (value.match(StringValue(_ == wire => true))) {
				return name;
			}
		}
		return fail("WPX6124", 'the default of attribute `${attribute.name}` is not one of its enum values.', position);
	}

	static function array(values:Array<Expr>, position:Position):Expr {
		return {expr: EArrayDecl(values), pos: position};
	}

	/**
		The constructor or constant `name`, as typed code: a path would be resolved where the
		author reads the attribute, where the enum may be private to another module or a
		local may have the name of its package.
	**/
	static function constructor(choice:ChoiceType, name:String, enumNames:Map<String, String>, position:Position):Expr {
		final reference = switch choice {
			case Constructors(reference): reference;
			case Words(set): return ClosedSet.constant(set, enumNames.get(name), position);
		};
		final field = reference.get().constructs.get(name);
		// Haxe types the enum itself as an AEnumStatics structure, which a macro cannot make; the constructor carries the type that is used.
		final owner:TypedExpr = {expr: TTypeExpr(TEnumDecl(reference)), pos: position, t: TEnum(reference, [])};
		return Context.storeTypedExpr({
			expr: TField(owner, FEnum(reference, field)),
			pos: position,
			t: field.type
		});
	}
}
#end
