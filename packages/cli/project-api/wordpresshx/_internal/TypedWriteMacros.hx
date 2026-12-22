package wordpresshx._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.ExprTools;
import haxe.macro.Type;
import haxe.macro.TypedExprTools;
import wordpresshx.WordPress;
import wordpresshx._internal.PluginError;
import wordpresshx._internal.PluginErrors;
import wordpresshx._internal.TypedReadMacros;

/**
	The compile-time half of `Posts.update`: it finds the post type class in
	the type of the post, checks the fields against the class, and expands to
	a call of `TypedWrites` with the meta keys, which come from the plan in
	the private compile, as for the reads (`TypedReadMacros`).
**/
@:access(wordpresshx.WordPress)
@:access(wordpresshx._internal.TypedReadMacros)
final class TypedWriteMacros {
	/** The classes with a write, in which `reportUnused` looks for a result that nothing uses. */
	static var writers:Array<Ref<ClassType>> = [];

	static var unusedCheckRegistered = false;

	public static function update(post:Null<Expr>, fields:Null<Expr>, checked:Bool):Expr {
		final position = Context.currentPos();
		final name = checked ? "Posts.update" : "Posts.updateWithoutPermissionCheck";
		if (TypedReadMacros.quiet()) {
			return displayed(post, fields);
		}
		WordPress.refuseEmptyCall(name, [post, fields], name + "(task, {due: \"\"})");
		TypedReadMacros.requireArgument(post, "`" + name + "` is called without a post", name + "(task, {due: \"\"})", position);
		TypedReadMacros.requireArgument(fields, "`" + name + "` is called without fields", name + "(" + ExprTools.toString(post) + ", {due: \"\"})", position);
		final typedPost = Context.typeExpr(post);
		final owner = postTypeClass(typedPost.t);
		if (owner == null) {
			PluginErrors.UpdatePostNotTyped.fail("`" + name + "` post `" + PluginError.quote(ExprTools.toString(post)) + "` has the type `"
				+ PluginError.typeText(typedPost.t) + "`, not `PostOf<T>`",
				post.pos);
		}
		final values = switch TypedReadMacros.pluginType(owner, PluginError.quote(ExprTools.toString(post)), "`" + name + "` post", post.pos,
			"a post type class that it declares") {
			case PluginType(_, className, postType, meta):
				{
					postType: postType,
					items: meta == null ? [] : metaValues(name, fields, className, meta),
					reader: TypedReadMacros.metaReader(owner, meta, post.pos)
				};
			case CoreType(_) | CoreRecord:
				PluginErrors.WordPressHxDefect.fail("the post type class of `" + name + "` reads as a post type of WordPress", position);
		};
		requireUse();
		final stored = Context.storeTypedExpr(typedPost);
		final postType = values.postType;
		final items = values.items;
		final reader = values.reader;
		return macro @:pos(position) {
			final wphxWritePost = $stored;
			final wphxWriteValues:Array<wordpresshx.api._internal.TypedWrites.MetaValue> = $a{items};
			@:privateAccess wordpresshx.api._internal.TypedWrites.update(wphxWritePost, $v{postType}, wphxWriteValues, $reader, $v{checked});
		};
	}

	/** The class `C` of a `PostOf<C>`, through typedefs and `Null`; null for any other type. */
	static function postTypeClass(type:Type):Null<Ref<ClassType>> {
		return switch type {
			case TAbstract(_.get() => {pack: [], name: "Null"}, [inner]): postTypeClass(inner);
			case TType(_.get() => {module: "wordpresshx.api.PostOf", name: "PostOf"}, [record]):
				switch Context.follow(record) {
					case TInst(owner, []) if (!owner.get().kind.match(KTypeParameter(_))): owner;
					case _: null;
				}
			case TType(_, _): postTypeClass(Context.follow(type, true));
			case TLazy(resolve): postTypeClass(resolve());
			case TMono(_.get() => bound) if (bound != null): postTypeClass(bound);
			case _: null;
		}
	}

	/** Each field given, in the order they are written, as a call of the `TypedWrites` function of its type. Haxe itself refuses a field given twice. */
	static function metaValues(name:String, fields:Expr, className:String, meta:Array<wordpresshx.plan.PluginPlan.PluginPostMeta>):Array<Expr> {
		if (meta.length == 0) {
			PluginErrors.UpdateWithoutMeta.fail("`" + name + "` is given a post of `" + className + "`, which has no fields", WordPress.simpleName(className),
				fields.pos);
		}
		final exampleValue = switch meta[0].kind {
			case StringMeta(_): "\"\"";
			case IntMeta(_): "0";
			case BoolMeta(_): "false";
		};
		final example = "{" + meta[0].field + ": " + exampleValue + "}";
		final given = switch WordPress.unwrapped(fields).expr {
			case EObjectDecl(given) if (given.length > 0): given;
			case EObjectDecl(_) | EBlock([]):
				PluginErrors.UpdateFieldsForm.fail("`" + name + "` names no field to change", example, fields.pos);
			case _:
				PluginErrors.UpdateFieldsForm.fail("`" + name + "` fields are `" + PluginError.quote(ExprTools.toString(fields)) + "`, not an object literal",
					example, fields.pos);
		};
		return [
			for (item in given) {
				final value = item.expr;
				final field = Lambda.find(meta, known -> known.field == item.field);
				if (field == null) {
					PluginErrors.UpdateUnknownField.fail("`" + name + "` names `" + item.field + "`, which the post type class `" + className
						+ "` does not have", item.field,
						PluginError.nameChoice(item.field, [for (known in meta) known.field]), value.pos);
				}
				switch field.kind {
					case StringMeta(_):
						macro @:pos(value.pos) wordpresshx.api._internal.TypedWrites.text($v{field.key}, ($value : Null<String>));
					case IntMeta(_):
						macro @:pos(value.pos) wordpresshx.api._internal.TypedWrites.number($v{field.key}, ($value : Null<Int>));
					case BoolMeta(_):
						macro @:pos(value.pos) wordpresshx.api._internal.TypedWrites.flag($v{field.key}, ($value : Null<Bool>));
				}
			}
		];
	}

	/** An editor's request, or the browser script's compile: the arguments typed, then a throw with the result's type. */
	static function displayed(post:Null<Expr>, fields:Null<Expr>):Expr {
		final typed = post == null
			|| WordPress.isNullLiteral(post) ? null : try Context.typeExpr(post) catch (error:haxe.macro.Expr.Error) null;
		final owner = typed == null ? null : postTypeClass(typed.t);
		final record = owner == null ? macro :{} : Context.toComplexType(TInst(owner, []));
		return TypedReadMacros.placeholder([post, fields], macro :wordpresshx.api.PostUpdate<$record>);
	}

	/** Look, after typing, for a write in the current class whose result nothing uses. */
	static function requireUse():Void {
		final writer = Context.getLocalClass();
		if (writer != null) {
			writers.push(writer);
		}
		if (unusedCheckRegistered) {
			return;
		}
		unusedCheckRegistered = true;
		Context.onAfterTyping(_ -> {
			final checked:Array<String> = [];
			for (writer in writers) {
				final path = writer.toString();
				if (checked.indexOf(path) < 0) {
					checked.push(path);
					final owner = writer.get();
					final fields = owner.fields.get().concat(owner.statics.get());
					if (owner.constructor != null) {
						fields.push(owner.constructor.get());
					}
					for (field in fields) {
						final body = field.expr();
						if (body != null) {
							reportUnused(body, true, body.pos);
						}
					}
				}
			}
			writers = [];
		});
	}

	/** Report each write in `expression` that is a statement; `used` tells whether the value of `expression` itself is used. */
	static function reportUnused(expression:TypedExpr, used:Bool, position:Position):Void {
		switch expression.expr {
			case TCall({
				expr: TField(_, FStatic(_.get() => {module: "wordpresshx.api._internal.TypedWrites", name: "TypedWrites"}, _.get() => {name: "update"}))
			}, arguments):
				if (!used) {
					PluginErrors.UpdateResultUnused.report("The result of `Posts.update` is not used, so nothing would tell that the write was refused",
						position);
				}
				for (argument in arguments) {
					reportUnused(argument, true, argument.pos);
				}
			case TBlock(items):
				for (index in 0...items.length) {
					reportUnused(items[index], used && index == items.length - 1, expression.pos);
				}
			case TParenthesis(inner) | TMeta(_, inner):
				reportUnused(inner, used, position);
			case TIf(condition, then, otherwise):
				reportUnused(condition, true, condition.pos);
				reportUnused(then, used, then.pos);
				if (otherwise != null) {
					reportUnused(otherwise, used, otherwise.pos);
				}
			case TSwitch(subject, cases, fallback):
				reportUnused(subject, true, subject.pos);
				for (item in cases) {
					reportUnused(item.expr, used, item.expr.pos);
				}
				if (fallback != null) {
					reportUnused(fallback, used, fallback.pos);
				}
			case TTry(body, catches):
				reportUnused(body, used, body.pos);
				for (item in catches) {
					reportUnused(item.expr, used, item.expr.pos);
				}
			case TWhile(condition, body, _) | TFor(_, condition, body):
				reportUnused(condition, true, condition.pos);
				reportUnused(body, false, body.pos);
			case TFunction(definition):
				// A function's value leaves it through `return`.
				reportUnused(definition.expr, false, definition.expr.pos);
			case _:
				TypedExprTools.iter(expression, child -> reportUnused(child, true, child.pos));
		}
	}
}
#end
