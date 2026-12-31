package wordpress.hx.gutenberg.block._internal;

#if macro
import haxe.io.Path;
import haxe.macro.Context;
import haxe.macro.Type;
import haxe.macro.TypedExprTools;

/**
	Haxe expands Map.exists and Map.set into calls through IMap. A local
	initialized with new Map<String, Bool>() has a known implementation
	only while it stays local. Account for every use, including arguments
	to the allowed calls. The effect checker still walks those arguments.
**/
function localMembershipMap(body:TypedExpr, local:TVar, value:TypedExpr):Bool {
	switch value.expr {
		case TNew(owner, [TInst(key, []), TAbstract(flag, [])], [])
			if (owner.get().module == "haxe.ds.Map" && key.get().module == "String" && flag.get().module == "StdTypes" && flag.get().name == "Bool"):
			if (!nativeStringMap(owner.get(), value.t)) {
				return false;
			}
		case _:
			return false;
	}

	var safe = true;
	function visit(expression:TypedExpr, nested:Bool):Void {
		if (!safe) {
			return;
		}
		switch expression.expr {
			case TCall({expr: TField({expr: TCast({expr: TLocal(v)}, null)}, FInstance(owner, _, field))}, arguments)
				if (!nested && v.id == local.id && membershipMethod(owner.get(), field.get())):
				for (argument in arguments) {
					visit(argument, false);
				}
			case TLocal(v) if (v.id == local.id):
				safe = false;
			case TFunction(code):
				visit(code.expr, true);
			case _:
				TypedExprTools.iter(expression, child -> visit(child, nested));
		}
	}
	visit(body, false);
	return safe;
}

private function membershipMethod(owner:ClassType, field:ClassField):Bool {
	return owner.module == "haxe.Constraints"
		&& owner.name == "IMap"
		&& (field.name == "exists" || field.name == "set")
		&& standard(owner, "haxe/Constraints.hx");
}

/**
	The Genes specialization uses native Map.has and Map.set. The ordinary
	JavaScript backend can convert keys to property names instead. Require
	the actual standard constructor and the specialization shipped with the
	active generator, since a project can supply its own StringMap or EsMap.
**/
private function nativeStringMap(owner:ClassType, type:Type):Bool {
	if (!Context.defined("genes.ts") || !owner.kind.match(KAbstractImpl(_)) || !standard(owner, "haxe/ds/Map.hx")) {
		return false;
	}
	final map = switch Context.followWithAbstracts(type) {
		case TInst(c, [_]) if (c.get().module == "haxe.ds.StringMap"): c.get();
		case _: return false;
	};
	if (map.superClass == null) {
		return false;
	}
	final parent = map.superClass.t.get();
	final root = Path.directory(Path.directory(Context.resolvePath("genes/Generator.hx")));
	return parent.module == "genes.util.EsMap"
		&& source(map) == Path.join([root, "haxe/ds/StringMap.hx"])
		&& source(parent) == Path.join([root, "genes/util/EsMap.hx"])
		&& Path.normalize(Context.resolvePath("js/lib/Map.hx")) == Path.join([Path.directory(Context.resolvePath("StdTypes.hx")), "js/lib/Map.hx"]);
}

private function standard(owner:ClassType, file:String):Bool {
	return source(owner) == Path.join([Path.directory(Context.resolvePath("StdTypes.hx")), file]);
}

private function source(owner:ClassType):String {
	return Path.normalize(Context.getPosInfos(owner.pos).file);
}
#end
