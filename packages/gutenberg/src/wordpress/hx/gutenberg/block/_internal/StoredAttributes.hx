package wordpress.hx.gutenberg.block._internal;

import wordpress.hx.gutenberg.block._internal.CommentValues.ObjectMap;
import wordpress.hx.gutenberg.browser.BrowserNode;

@:native("Object")
private extern class NativeObject {
	/** `assign({}, object, update)` is a copy of `object` with the properties of `update` in place of its own. */
	static function assign<T>(target:{}, object:T, update:{}):T;
}

/**
	Converts between the attributes that WordPress holds, whose enum
	attributes are `@:wpValue` strings, and the ones that Haxe code reads and
	returns, whose enum attributes are constructors.

	`EnumAttributeValues` writes the calls, with one mapping for each enum:
	`wires`, its strings, and `values`, the constructors at the same indexes.
	A value that is none of the enum's strings reads as the attribute's
	default (`CommentValues.choice`), as WordPress's parser and
	`WP_Block_Type::prepare_attributes_for_render` read it. A block without
	enum attributes uses nothing here.
**/
class StoredAttributes {
	/** An edit or save view that gets the attributes as `read` gives them. */
	public static function view<Attributes, Props:{final attributes:Attributes;}>(view:Props->BrowserNode, read:Attributes->Attributes):Props->BrowserNode {
		return props -> view(replace(props, {attributes: read(props.attributes)}));
	}

	/** `map`, a migration or a transform's function, from stored attributes to stored attributes. */
	public static function map<Source, Target>(map:Source->Target, read:Source->Source, write:Target->Target):Source->Target {
		return stored -> write(map(read(stored)));
	}

	/** As `map`, for a transform that merges several blocks. */
	public static function mapAll<Source, Target>(map:Array<Source>->Target, read:Source->Source, write:Target->Target):Array<Source>->Target {
		return stored -> write(map(stored.map(read)));
	}

	/** A copy of `object`, which keeps the properties that its Haxe class does not declare, such as `className`. */
	public static inline function replace<T>(object:T, update:{}):T {
		return NativeObject.assign({}, object, update);
	}

	/** `read`, which gives the same result each time for the same attributes object. */
	public static function remember<Attributes:{}>(read:Attributes->Attributes):Attributes->Attributes {
		final results = new ObjectMap<Attributes, Attributes>();
		return stored -> {
			final known = results.get(stored).orNull();
			if (known != null) {
				return known;
			}
			final result = read(stored);
			results.set(stored, result);
			return result;
		};
	}

	/** The `@:wpValue` string of `value`. */
	public static function string<E>(wires:Array<String>, values:Array<E>, value:E):String {
		return wires[values.indexOf(value)];
	}

	/** The `@:wpValue` string of each of `items`. */
	public static function strings<E>(wires:Array<String>, values:Array<E>, items:Array<E>):Array<String> {
		return items.map(item -> string(wires, values, item));
	}
}
