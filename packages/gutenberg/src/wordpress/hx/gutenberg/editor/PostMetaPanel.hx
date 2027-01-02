package wordpress.hx.gutenberg.editor;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
#else
import genes.ts.Unknown;
import genes.ts.UnknownNarrow;
import wordpress.hx.gutenberg.components.SelectControl;
import wordpress.hx.gutenberg.components.SelectControlProps.SelectOption;
import wordpress.hx.gutenberg.components.TextControl;
import wordpress.hx.gutenberg.components.TextControlProps.TextControlType;
import wordpress.hx.gutenberg.components.ToggleControl;
import wordpress.hx.gutenberg.editor.EditorPlugins.RegisteredEditorPlugin;
import wordpress.hx.gutenberg.react.Hooks.useState;
import wordpress.hx.gutenberg.react.ReactTypes.ReactKey;
import wordpress.hx.gutenberg.react.ReactTypes.ReactNode;

/**
	JavaScript's `Object.assign` into a new empty object, for records of one
	type: the object, with the fields of `record`, then the keys of `left`,
	then the fields of `change`, is a record of that type, as each key of
	`left` is a field of it that holds `undefined`. `defineProperty` gives an
	object such a key.
**/
@:native("Object")
private extern class NativeObject {
	static function assign<T:{}>(target:{}, record:T, left:{}, change:T):T;
	static function defineProperty(target:{}, key:String, descriptor:PropertyWithoutValue):{};
}

/** A property that holds `undefined`, enumerable, so that `Object.assign` copies it. */
private typedef PropertyWithoutValue = {
	final configurable:Bool;
	final enumerable:Bool;
	final writable:Bool;
}

/** One field of the panel, read from the post's meta record and bound to the edit of its value. */
private enum BoundField {
	BoundText(key:String, label:String, value:String, set:String->Void);
	BoundInt(key:String, label:String, value:Int, help:String, set:Int->Void);
	BoundChoice(key:String, label:String, value:String, choices:Array<SelectOption>, set:String->Void);
	BoundBool(key:String, label:String, value:Bool, set:Bool->Void);
}

private typedef TextFieldProps = {
	final ?key:ReactKey;
	final fallback:Null<String>;
	final label:String;
	final value:String;
	final set:String->Void;
}

private typedef ChoiceFieldProps = {
	final ?key:ReactKey;
	final fallback:Null<String>;
	final label:String;
	final value:String;
	final choices:Array<SelectOption>;
	final set:String->Void;
}

private typedef IntFieldProps = {
	final ?key:ReactKey;
	final fallback:Null<String>;
	final label:String;
	final value:Int;
	final help:String;
	final set:Int->Void;
}

/** Text of a number field that is no whole number in range, and the value it was typed over. */
private typedef IntDraft = {
	final text:String;
	final base:Int;
}

private typedef BoolFieldProps = {
	final ?key:ReactKey;
	final fallback:Null<String>;
	final label:String;
	final value:Bool;
	final set:Bool->Void;
}

/** A node with a key, for a component of the plugin's own, whose props have none. */
private typedef KeyedProps = {
	final ?key:ReactKey;
	final children:ReactNode;
}
#end

/**
	A panel of the block editor's Document settings that edits typed post
	meta of one post type, registered as one plugin of WordPress's editor
	plugin registry. `WordPress.plugin({editor: [Editor.metaPanel(...)]})`
	registers its panels with it.

	The panel is shown only in the editor of its post type, and only with the
	fields that the current user may write in the post that the editor opens,
	as the plugin's PHP tells the editor in its settings (`PostMetaAccess`):
	none while that answer is missing or about another post, and no panel when
	the user may write no field. Each field edits the post's meta through
	core-data, so an edit is an undo level of the editor and is saved with
	the post. A `String` is a text field, an `Int` a number field from
	-2147483648 to 2147483647, a `Bool` a toggle, and a `String` with
	`choices` a list to choose from; with `controls`
	(`registerWithControls`), a field may have no control instead, or a
	component of the plugin's own that receives its `MetaControl`.
**/
class PostMetaPanel {
	/**
		Register the panel `title` of `postType`'s editor as the editor plugin
		`name`, with `fields` in that order. `access` reads the plugin's own
		key of the editor settings. Direct callers must decode that value with
		`PostMetaAccess.decode` before returning it. The fields must use an
		anonymous record of optional fields because each edit copies a partial
		record into a plain object. `wphx build` supplies both from the post type.
	**/
	public static macro function register(name:Expr, postType:Expr, title:Expr, access:Expr, fields:Expr, ?fallbackHelp:Expr):Expr {
		final notice = fallbackHelp ?? macro null;
		return checked(macro(@:privateAccess wordpress.hx.gutenberg.editor.PostMetaPanel.registerFields)($name, $postType, $title, $access, $fields, $notice),
			fields);
	}

	/**
		Register with the same record and `PostMetaAccess.decode` rules as
		`register`. Each field uses the panel's control, no control or a
		component of the plugin's own. `wphx build` writes this call for a
		panel with `controls` and `register` for one without, whose code
		stays apart so that a panel without `controls` keeps its script.
	**/
	public static macro function registerWithControls(name:Expr, postType:Expr, title:Expr, access:Expr, fields:Expr, ?fallbackHelp:Expr):Expr {
		final notice = fallbackHelp ?? macro null;
		return checked(macro(@:privateAccess wordpress.hx.gutenberg.editor.PostMetaPanel.registerControls)($name, $postType, $title, $access, $fields,
			$notice), fields);
	}

	#if macro
	/**
		Type the whole call once, so enum constructors and callbacks keep their
		expected types. Both runtime methods take an Array of field or control
		enums whose single type argument is the record copied on each edit.
	**/
	static function checked(call:Expr, fields:Expr):Expr {
		final typed = Context.typeExpr(call);
		final valid = switch typed.expr {
			case TCall({t: TFun([_, _, _, _, {t: TInst(_, [TEnum(_, [meta])])}, _], _)}, _):
				switch Context.follow(meta) {
					case TAnonymous(record):
						Lambda.foreach(record.get().fields,
							field -> field.meta.has(":optional") && field.kind.match(FVar(AccNormal, AccNormal | AccNo | AccNever)));
					case _: false;
				}
			case _: false;
		};
		if (!valid) {
			Context.error("WPX6306: a meta panel copies edits into a plain object. Use an anonymous record of optional fields like { ?due:String }.",
				fields.pos);
		}
		return Context.storeTypedExpr(typed);
	}
	#else

	/** The smallest and largest `Int` that WordPress stores for a field, as the meta's REST schema allows. */
	static inline final MIN_INT = -2147483648;

	static inline final MAX_INT = 2147483647;

	static final WHOLE_NUMBER = ~/^-?[0-9]+$/;

	// Keep both emitted registration names stable while Haxe checks each call through the macros above.

	@:native("register")
	static function registerFields<Settings, Meta:{}>(name:PluginName, postType:PostTypeName, title:String, access:Settings->Null<PostMetaAccess>,
			fields:Array<PostMetaField<Meta>>, fallbackHelp:Null<String>):RegisteredEditorPlugin {
		// Its own component, so its hooks run in the same order on every render, whichever post type the editor shows.
		final Panel = () -> panel(postType, title, access, fields, fallbackHelp);
		return EditorPlugins.register(name, () -> {
			final shown = CurrentPost.isType(postType);
			return <if {shown}>
				<Panel />
			<else>
				<></>
			</if>;
		});
	}

	@:native("registerWithControls")
	static function registerControls<Settings, Meta:{}>(name:PluginName, postType:PostTypeName, title:String, access:Settings->Null<PostMetaAccess>,
			fields:Array<PostMetaControl<Meta>>, fallbackHelp:Null<String>):RegisteredEditorPlugin {
		final Panel = () -> controlledPanel(postType, title, access, fields, fallbackHelp);
		return EditorPlugins.register(name, () -> {
			final shown = CurrentPost.isType(postType);
			return <if {shown}>
				<Panel />
			<else>
				<></>
			</if>;
		});
	}

	static function panel<Settings, Meta:{}>(postType:PostTypeName, title:String, access:Settings->Null<PostMetaAccess>, fields:Array<PostMetaField<Meta>>,
			fallbackHelp:Null<String>):ReactNode {
		final settings:Settings = EditorSettings.current();
		final meta = EntityProp.metaOfPost(postType);
		final id = EntityProp.ofPost(postType, "id");
		final writable = writableKeys(access(settings), id.first);
		final record = meta.first;
		final edit = meta.second;
		final fallback = fallbackFor(record, meta.third, fallbackHelp);
		final shown = [for (field in fields) if (writable.indexOf(keyOf(field)) >= 0) field];
		final left = record == null ? {} : leftOut(fields, record);
		final bound = record == null ? [] : [for (field in shown) bind(field, record, left, edit)];
		return <if {bound.length > 0}>
			<PluginDocumentSettingPanel name="meta" title={title}>
				{[for (field in bound) control(field, fallback)]}
			</PluginDocumentSettingPanel>
		<else>
			<></>
		</if>;
	}

	/** An answer for a different post never enables fields in the current editor. */
	static function writableKeys(access:Null<PostMetaAccess>, postId:Null<Int>):Array<String> {
		return access != null && postId != null && access.postId == postId ? access.writable : [];
	}

	static function keyOf<Meta>(field:PostMetaField<Meta>):String {
		return switch field {
			case TextMeta(key, _, _, _, _) | IntMeta(key, _, _, _, _, _) | ChoiceMeta(key, _, _, _, _, _) | BoolMeta(key, _, _, _, _): key;
		};
	}

	/**
		The field with its value in `record`, or its default when the record
		holds none of its type. An edit passes the whole meta record with the
		field's new value: core-data keeps the edit as passed for redo, which
		would otherwise replace the post's meta with the one field. The keys
		of `left` are left out of it.
	**/
	static function bind<Meta:{}>(field:PostMetaField<Meta>, record:Meta, left:{}, edit:Meta->Void):BoundField {
		return switch field {
			case TextMeta(key, label, initial, read, write):
				final stored = read(record);
				final shown = stored != null && Std.isOfType(stored, String) ? stored : initial;
				BoundText(key, label, shown, value -> edit(NativeObject.assign({}, record, left, write(value))));
			case IntMeta(key, label, initial, help, read, write):
				final stored = read(record);
				final shown = stored != null && Std.isOfType(stored, Int) ? stored : initial;
				BoundInt(key, label, shown, help, value -> edit(NativeObject.assign({}, record, left, write(value))));
			case ChoiceMeta(key, label, initial, choices, read, write):
				final stored = read(record);
				final shown = stored != null && Lambda.exists(choices, choice -> choice.value == stored) ? stored : initial;
				BoundChoice(key, label, shown, choices, value -> edit(NativeObject.assign({}, record, left, write(value))));
			case BoolMeta(key, label, initial, read, write):
				final stored = read(record);
				final shown = stored != null && Std.isOfType(stored, Bool) ? stored : initial;
				BoundBool(key, label, shown, value -> edit(NativeObject.assign({}, record, left, write(value))));
		};
	}

	/**
		The keys whose value `record` holds as null, each holding `undefined`.
		The REST API reads a stored value that the meta's schema refuses, such
		as an `Int` outside 32 bits or a word that is no choice, as null, and answers a save of that null
		with 500 (`rest_invalid_stored_value`). core-data merges each edit of
		`meta` with the record, so a key that an edit leaves out would come
		back as null; a key that holds `undefined` stays, and JSON leaves it
		out of the save, so the stored value stays as it is until the field is
		set.
	**/
	static function leftOut<Meta:{}>(fields:Array<PostMetaField<Meta>>, record:Meta):{} {
		final left:{} = {};
		for (field in fields) {
			final unread = switch field {
				case TextMeta(_, _, _, read, _): read(record) == null;
				case IntMeta(_, _, _, _, read, _): read(record) == null;
				case ChoiceMeta(_, _, _, _, read, _): read(record) == null;
				case BoolMeta(_, _, _, read, _): read(record) == null;
			};
			if (unread) {
				NativeObject.defineProperty(left, keyOf(field), {configurable: true, enumerable: true, writable: true});
			}
		}
		return left;
	}

	/**
		`panel` for fields with controls: the same reads in the same order, and
		a control for each field that has one and that the user may write. A
		field without a control still counts for `leftOut`, as its value is in
		each edit; a panel whose writable fields have no control is not shown.
	**/
	static function controlledPanel<Settings, Meta:{}>(postType:PostTypeName, title:String, access:Settings->Null<PostMetaAccess>,
			fields:Array<PostMetaControl<Meta>>, fallbackHelp:Null<String>):ReactNode {
		final settings:Settings = EditorSettings.current();
		final meta = EntityProp.metaOfPost(postType);
		final id = EntityProp.ofPost(postType, "id");
		final writable = writableKeys(access(settings), id.first);
		final record = meta.first;
		final edit = meta.second;
		final fallback = fallbackFor(record, meta.third, fallbackHelp);
		final shown = [
			for (field in fields)
				if (hasControl(field) && writable.indexOf(keyOf(fieldOf(field))) >= 0) field
		];
		final left = record == null ? {} : leftOut([for (field in fields) fieldOf(field)], record);
		final nodes = record == null ? [] : [for (field in shown) controlOf(field, record, left, edit, fallback)];
		return <if {nodes.length > 0}>
			<PluginDocumentSettingPanel name="meta" title={title}>
				{nodes}
			</PluginDocumentSettingPanel>
		<else>
			<></>
		</if>;
	}

	static function hasControl<Meta>(field:PostMetaControl<Meta>):Bool {
		return switch field {
			case Omitted(_): false;
			case Generated(_) | OwnText(_, _, _, _, _, _) | OwnInt(_, _, _, _, _, _) | OwnBool(_, _, _, _, _, _): true;
		};
	}

	/** The field itself, for its key and for `leftOut`, which read only its key and its value. */
	static function fieldOf<Meta>(field:PostMetaControl<Meta>):PostMetaField<Meta> {
		return switch field {
			case Generated(field) | Omitted(field): field;
			case OwnText(key, label, initial, read, write, _): TextMeta(key, label, initial, read, write);
			// The help text shows only in the panel's own number field.
			case OwnInt(key, label, initial, read, write, _): IntMeta(key, label, initial, "", read, write);
			case OwnBool(key, label, initial, read, write, _): BoolMeta(key, label, initial, read, write);
		};
	}

	/**
		The control of a field: the panel's own (`bind`, `control`), none for
		a hidden field, or the plugin's component with the field's
		`MetaControl`. An edit passes the whole meta record, as `bind`'s do.
	**/
	static function controlOf<Meta:{}>(field:PostMetaControl<Meta>, record:Meta, left:{}, edit:Meta->Void, fallback:String->Null<String>):ReactNode {
		final change = (next:Meta) -> edit(NativeObject.assign({}, record, left, next));
		return switch field {
			case Generated(field): control(bind(field, record, left, edit), fallback);
			case Omitted(_): null;
			case OwnText(key, label, initial, read, write, view):
				ownText(key, metaControl(label, read(record), initial, isText, value -> change(write(value))), view);
			case OwnInt(key, label, initial, read, write, view):
				ownInt(key, metaControl(label, read(record), initial, isWholeNumber, value -> change(write(value))), view);
			case OwnBool(key, label, initial, read, write, view):
				ownBool(key, metaControl(label, read(record), initial, isFlag, value -> change(write(value))), view);
		};
	}

	/**
		A field's `MetaControl`: the stored value when `accepts` takes it, else
		the field's default, and a `set` that writes only a value that
		`accepts` takes.
	**/
	static function metaControl<T>(label:String, stored:Null<T>, initial:T, accepts:Null<T>->Bool, write:T->Void):MetaControl<T> {
		final value:T = stored != null && accepts(stored) ? stored : initial;
		return {
			value: value,
			set: next -> if (accepts(next)) write(next),
			label: label
		};
	}

	/**
		The plugin's component of a `String` field, rendered as its own
		component, so that it may call hooks, with the field's `MetaControl`.
		`ownInt` and `ownBool` are the same for the other types: the HXX checks
		of Genes refuse a prop whose type is a type parameter of the function
		that renders it (wordpresshx-g4.17).
	**/
	static function ownText(key:String, control:MetaControl<String>, view:MetaControl<String>->ReactNode):ReactNode {
		final View = view;
		return <Keyed key={key}>
			<View label={control.label} set={control.set} value={control.value} />
		</Keyed>;
	}

	static function ownInt(key:String, control:MetaControl<Int>, view:MetaControl<Int>->ReactNode):ReactNode {
		final View = view;
		return <Keyed key={key}>
			<View label={control.label} set={control.set} value={control.value} />
		</Keyed>;
	}

	static function ownBool(key:String, control:MetaControl<Bool>, view:MetaControl<Bool>->ReactNode):ReactNode {
		final View = view;
		return <Keyed key={key}>
			<View label={control.label} set={control.set} value={control.value} />
		</Keyed>;
	}

	static function Keyed(props:KeyedProps):ReactNode {
		return props.children;
	}

	static function isText(value:Null<String>):Bool {
		return Std.isOfType(value, String);
	}

	/** Whether `value` is a whole number from -2147483648 to 2147483647: Haxe's `Int` check in JavaScript. */
	static function isWholeNumber(value:Null<Int>):Bool {
		return Std.isOfType(value, Int);
	}

	static function isFlag(value:Null<Bool>):Bool {
		return Std.isOfType(value, Bool);
	}

	/**
		A saved null means the REST schema refused the stored value. An edit
		of another field replaces that null with an own undefined (leftOut).
		Neither a missing key nor a real edit back to the default is evidence
		of a fallback. Never pass the saved data itself to a control.
	**/
	static function fallbackFor<Meta:{}>(record:Null<Meta>, saved:Unknown, message:Null<String>):String->Null<String> {
		final original = UnknownNarrow.record(saved);
		final current = UnknownNarrow.record(Unknown.fromBoundary(record));
		return key -> {
			if (original == null || current == null || !current.hasOwn(key) || !UnknownNarrow.isNull(original.get(key))) {
				return null;
			}
			final value = current.get(key);
			return UnknownNarrow.isNull(value) || UnknownNarrow.isUndefined(value) ? message : null;
		};
	}

	static function control(field:BoundField, fallback:String->Null<String>):ReactNode {
		return switch field {
			case BoundText(key, label, value, set): <TextField key={key} label={label} value={value} fallback={fallback(key)} set={set} />;
			case BoundInt(key, label, value, help, set): <IntField key={key} label={label} value={value} fallback={fallback(key)} help={help} set={set} />;
			case BoundChoice(key, label, value, choices,
				set): <ChoiceField key={key} label={label} value={value} fallback={fallback(key)} choices={choices} set={set} />;
			case BoundBool(key, label, value, set): <BoolField key={key} label={label} value={value} fallback={fallback(key)} set={set} />;
		};
	}

	static function TextField(props:TextFieldProps):ReactNode {
		return <TextControl __next40pxDefaultSize={true} help={props.fallback} label={props.label} value={props.value} onChange={props.set} />;
	}

	static function ChoiceField(props:ChoiceFieldProps):ReactNode {
		return
			<SelectControl __next40pxDefaultSize={true} help={props.fallback} label={props.label} value={props.value} options={props.choices} onChange={props.set} />;
	}

	/**
		A number field. While its text is a whole number in range, the field
		shows the stored value, so undo and redo show what they restore, and
		each change of the number is an edit. Other text, such as an empty
		field, a minus sign alone, a fraction or a number out of range, stays as
		it is typed, marked invalid with the help text, and edits nothing,
		until the value changes otherwise (undo, redo, another control): the
		field then shows the new value.
	**/
	static function IntField(props:IntFieldProps):ReactNode {
		final draft = useState((null : Null<IntDraft>));
		final typed = draft.value;
		if (typed != null && typed.base != props.value) {
			// The value changed since the text was typed: the text no longer applies.
			draft.set(null);
		}
		final current = typed != null && typed.base == props.value ? typed : null;
		final text = current == null ? Std.string(props.value) : current.text;
		final invalid = current != null;
		final change = (next:String) -> {
			final whole = wholeNumber(next);
			if (whole == null) {
				draft.set({text: next, base: props.value});
			} else {
				draft.set(null);
				if (whole != props.value) {
					props.set(whole);
				}
			}
		};
		final help:ReactNode = invalid ? props.help : props.fallback;
		return
			<TextControl __next40pxDefaultSize={true} ariaInvalid={invalid} help={help} label={props.label} max={MAX_INT} min={MIN_INT} onChange={change} step={1} type={TextControlType.Number} value={text} />;
	}

	static function BoolField(props:BoolFieldProps):ReactNode {
		return <ToggleControl checked={props.value} help={props.fallback} label={props.label} onChange={props.set} />;
	}

	/** `text` as an `Int` when it is a whole number from -2147483648 to 2147483647; null otherwise. */
	static function wholeNumber(text:String):Null<Int> {
		if (!WHOLE_NUMBER.match(text)) {
			return null;
		}
		final number = Std.parseFloat(text);
		return number < MIN_INT || number > MAX_INT ? null : Std.int(number);
	}
	#end
}
