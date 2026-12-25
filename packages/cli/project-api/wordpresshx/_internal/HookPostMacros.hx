package wordpresshx._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;

/**
	The compile-time half of `HookPost.as` and `HookPost.hasType`: the post
	type reference is checked and resolved as `Posts.find` does it.
**/
@:access(wordpresshx._internal.TypedReadMacros)
final class HookPostMacros {
	public static function as(self:Expr, postType:Null<Expr>):Expr {
		final position = Context.currentPos();
		if (TypedReadMacros.quiet()) {
			final reference = TypedReadMacros.displayedReference(postType);
			final record = reference.record;
			return TypedReadMacros.placeholder([self, reference.statement], macro :Null<$record>);
		}
		final type = readType("as", postType, position);
		final call = switch type {
			case CoreType(name):
				final coreType = TypedReadMacros.coreConstant(name, position);
				macro @:pos(position) @:privateAccess wordpresshx.api._internal.HookPosts.core(wphxHookPost, $coreType);
			case CoreRecord:
				macro null;
			case PluginType(reference, _, name, meta):
				final reader = TypedReadMacros.metaReader(reference, meta, postType.pos);
				macro @:pos(position) @:privateAccess wordpresshx.api._internal.HookPosts.typed(wphxHookPost, $v{name}, $reader);
		};
		return macro @:pos(position) {
			final wphxHookPost:wordpresshx.api.HookPost = $self;
			$call;
		};
	}

	public static function hasType(self:Expr, postType:Null<Expr>):Expr {
		final position = Context.currentPos();
		if (TypedReadMacros.quiet()) {
			return TypedReadMacros.placeholder([self, TypedReadMacros.displayedReference(postType).statement], macro :Bool);
		}
		final name = TypedReadMacros.postTypeName(readType("hasType", postType, position));
		return macro @:pos(position) @:privateAccess wordpresshx.api._internal.HookPosts.hasType($self, $v{name});
	}

	static function readType(act:String, postType:Null<Expr>, position:Position):TypedReadMacros.ReadType {
		TypedReadMacros.requireArgument(postType, "`" + act + "` of a `HookPost` is called without a post type", "post." + act + "(Post)", position);
		return TypedReadMacros.readType(postType, "`HookPost." + act + "` post type");
	}
}
#end
