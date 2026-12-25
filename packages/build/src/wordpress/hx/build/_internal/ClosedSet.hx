package wordpress.hx.build._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;

/** One constant of a closed set: its name in Haxe, the word that WordPress stores, and its declaration. */
typedef ClosedSetConstant = {
	final name:String;

	/** The word; null when the constant's value is not a literal. */
	final word:Null<String>;

	/** Whether the constant has no value, as `final Fiction;`, for which Haxe takes its name. */
	final unwritten:Bool;

	final field:ClassField;
}

/**
	Reads a closed set of words: an `enum abstract` over `String`, such as
	`enum abstract Shelf(String) {final Fiction = "fiction";}`. A value is
	its word on every target, so JSON, markup and `switch` take it as it is.

	It only reads. Each declaration that takes a closed set reports with its
	own words what it cannot take (`WordPress.closedSet` for post meta and
	block attributes, `WordPress.enumConstants` for routes and loaders, and
	`BlockAttributeDeriver` for a block that no plugin declares).
**/
final class ClosedSet {
	/** The enum abstract over `String` that `type` is, through typedefs; null for another type, also for `Null<T>`. */
	public static function of(type:Type):Null<Ref<AbstractType>> {
		return switch type {
			case TMono(_) | TLazy(_) | TType(_, _):
				final next = Context.follow(type, true);
				next == type ? null : of(next);
			case TAbstract(reference, []) if (reference.get().meta.has(":enum")):
				switch Context.follow(reference.get().type) {
					case TInst(_.get() => {pack: [], name: "String"}, []): reference;
					case _: null;
				}
			case _: null;
		};
	}

	/** The closed set of the field `name` of the class `owner`, or null for a field of another type. */
	public static function ofField(owner:ClassType, name:String):Null<Ref<AbstractType>> {
		final field = Lambda.find(owner.fields.get(), candidate -> candidate.name == name);
		return field == null ? null : of(field.type);
	}

	/** The constants, in declaration order. */
	public static function constants(set:Ref<AbstractType>):Array<ClosedSetConstant> {
		return [
			for (field in constantFields(set.get()))
				{
					name: field.name,
					word: word(field.expr()),
					unwritten: unwritten(field),
					field: field
				}
		];
	}

	/** The declarations of the constants of an enum abstract over any type, in order. */
	public static function constantFields(type:AbstractType):Array<ClassField> {
		final impl = type.impl;
		return impl == null ? [] : [for (field in impl.get().statics.get()) if (field.meta.has(":enum")) field];
	}

	/** The text that people read for a constant: its `@:label`, or `derivedLabel`. */
	public static function label(constant:ClosedSetConstant):String {
		return switch constant.field.meta.extract(":label") {
			case [{params: [{expr: EConst(CString(text))}]}]: text;
			case _: derivedLabel(constant.name);
		};
	}

	/** A constant's name in words, such as "Non fiction" for `NonFiction`. */
	public static function derivedLabel(name:String):String {
		final spaced = ~/([a-z0-9])([A-Z])/g.map(name, words -> words.matched(1) + " " + words.matched(2).toLowerCase());
		return StringTools.trim(StringTools.replace(spaced, "_", " "));
	}

	/** The type as Haxe code writes it: its path. */
	public static function path(set:Ref<AbstractType>):String {
		final type = set.get();
		return type.pack.concat([type.name]).join(".");
	}

	public static function complexType(set:Ref<AbstractType>):ComplexType {
		return Context.toComplexType(TAbstract(set, []));
	}

	/** The constant whose word is `word`, as Haxe inlines it: the word with the type of the set. */
	public static function constant(set:Ref<AbstractType>, word:String, position:Position):Expr {
		return Context.storeTypedExpr({expr: TConst(TString(word)), t: TAbstract(set, []), pos: position});
	}

	/** Every constant, as an array literal. */
	public static function all(set:Ref<AbstractType>, position:Position):Expr {
		final items = [
			for (entry in constants(set)) {
				final known = entry.word;
				if (known != null) {
					constant(set, known, position);
				}
			}
		];
		return macro @:pos(position) [$a{items}];
	}

	/** `NonFiction` as a word to store, `non-fiction`, for a fix. */
	public static function wordOf(name:String):String {
		final spaced = ~/([a-z0-9])([A-Z])/g.map(name, words -> words.matched(1) + "-" + words.matched(2));
		return StringTools.replace(spaced, "_", "-").toLowerCase();
	}

	/** Haxe gives a constant without a value its name, at the position of the whole declaration; a written value starts after `final`. */
	static function unwritten(field:ClassField):Bool {
		final value = field.expr();
		return value != null && Context.getPosInfos(value.pos).min <= Context.getPosInfos(field.pos).min;
	}

	static function word(value:Null<TypedExpr>):Null<String> {
		return switch value == null ? null : value.expr {
			case TConst(TString(text)): text;
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null): word(inner);
			case _: null;
		};
	}
}
#end
