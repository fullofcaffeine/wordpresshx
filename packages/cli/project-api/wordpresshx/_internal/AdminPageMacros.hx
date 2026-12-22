package wordpresshx._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.ExprTools;
import haxe.macro.Type;
import wordpresshx.WordPress;
import wordpresshx._internal.PluginError;
import wordpresshx._internal.PluginErrors;
import wordpresshx.plan.PhpTargetRules;
import wordpresshx.plan.PluginPlan;
import wordpresshx.plan.PluginPlanRules;

/** An admin page and where its body function is named, for the adapter name checks. */
typedef CollectedAdminPage = {
	final value:PluginAdminPage;
	final position:Position;
}

/**
	The compile-time half of `AdminPage.of` and `AdminPage.action`.

	`of` collects a page into the plugin plan and checks what it can see in
	the stock compile: the signature of the body in the markup package, the
	loader, the capability, and each action's form class and result. The
	reflaxe.php compile of the markup package checks the body again
	(`WordPress.checkMarkupCallbacks`), and the private compile the loader and
	the actions (`WordPress.checkPrivateCallbacks`, `checkForms`).

	`action` gives server HXX the target of a form: a `FormAction` of the
	form class, whose value is the action's name from the plan
	(`wordpress-hx-admin-actions`). It expands where `SettingsPage.url` does,
	with the same refusals (`AdminUrlMacros.inMarkup`).
**/
@:access(wordpresshx.WordPress)
@:access(wordpresshx._internal.AdminUrlMacros)
final class AdminPageMacros {
	static inline final EXAMPLE = "AdminPage.of(TaskPage.render, {capability: ManageOptions, load: Tasks.open})";
	static final OPTIONS = ["title", "capability", "load", "actions"];

	/** How the class checks of `WordPress.recordClass` name a form class. */
	static final FORM_CLASS:RecordClassRole = {
		call: "AdminPage.of",
		example: "Reschedule",
		noun: "Form class",
		builds: "the submitted values",
		holds: "a form class holds only the values that its form sends",
		ownModule: false,
		exampleField: "public final task:Int;"
	};

	/** Non-null only while `WordPress.plugin` types its `adminPages` entries. */
	static var collection:Null<Array<CollectedAdminPage>> = null;

	/** The action that sends each form class, by class name, over every page of the plugin. */
	static var forms:Map<String, String> = [];

	/** Type each listed admin page in source order, which is the order of the menu entries. */
	public static function collect(expression:Expr):Array<CollectedAdminPage> {
		final entries = switch expression.expr {
			case EArrayDecl(values): values;
			case _:
				PluginErrors.ListNotArrayLiteral.fail("`adminPages` is `" + shown(expression) + "`, not an array literal", "adminPages",
					"adminPages: [" + EXAMPLE + "]", expression.pos);
		};
		final pages:Array<CollectedAdminPage> = [];
		forms = [];
		for (entry in entries) {
			final before = pages.length;
			if (WordPress.isCall(entry, "of")) {
				collection = pages;
				final typed = Context.typeExpr(entry);
				collection = null;
				if (pages.length == before + 1 && WordPress.isMarker(typed, "AdminPageRegistration")) {
					continue;
				}
			}
			PluginErrors.ListEntryNotDeclaration.fail("`adminPages` entry `" + shown(entry) + "` is not an `AdminPage.of` call", EXAMPLE, entry.pos);
		}
		return pages;
	}

	public static function of(bodyExpr:Null<Expr>, options:Null<Expr>):Expr {
		final marker = macro wordpresshx.WordPress.AdminPageRegistration.collected;
		if (WordPress.isDisplayRequest()) {
			return WordPress.displayed([bodyExpr].concat(displayedOptions(options)), marker);
		}
		final position = Context.currentPos();
		final pages = collection;
		if (pages == null) {
			PluginErrors.DeclarationOutsideList.fail("`AdminPage.of` is called outside the `adminPages` of `WordPress.plugin`, so it adds no page",
				"AdminPage.of", "adminPages", position);
		}
		WordPress.refuseEmptyCall("AdminPage.of", [bodyExpr, options], EXAMPLE);
		final values = readOptions(bodyExpr, options);
		final method = WordPress.staticMethod(bodyExpr, "`AdminPage.of` body");
		final pluginSlug = WordPress.requiredDefine("wordpress-hx-project-id", position);
		final slug = PluginPlanRules.classSlug(pluginSlug, method.className);
		final simple = WordPress.simpleName(method.className);
		final settings = Lambda.find(WordPress.declaredPages, page -> page.slug == slug);
		if (settings != null) {
			PluginErrors.AdminPageSlugTwice.fail("The body function `"
				+ method.display
				+ "` and the settings class `"
				+ settings.className
				+ "` both give their page the slug `"
				+ slug
				+ "`, which comes from the class name",
				method.display, "Other"
				+ simple, bodyExpr.pos);
		}
		for (existing in pages) {
			if (existing.value.slug == slug) {
				PluginErrors.AdminPageSlugTwice.fail("The body functions `"
					+ existing.value.body.className
					+ "."
					+ existing.value.body.methodName
					+ "` and `"
					+ method.display
					+ "` both give their admin page the slug `"
					+ slug
					+ "`, which comes from the class name",
					method.display, "Other"
					+ simple, bodyExpr.pos);
			}
		}
		final capabilityExpr = values.get("capability");
		if (capabilityExpr == null) {
			PluginErrors.AdminPageWithoutCapability.fail("`AdminPage.of` names no `capability`, which decides who opens the page and runs its actions",
				position);
		}
		final pageCapability = capability(capabilityExpr);
		final loadExpr = values.get("load");
		final loaded = loadExpr == null ? null : loader(loadExpr);
		final body = pageBody(bodyExpr, method, loaded);
		final titleExpr = values.get("title");
		final words = PluginPlanRules.noticeName(simple).split("-").join(" ");
		final derived = WordPress.upperFirst(words);
		pages.push({
			value: {
				slug: slug,
				title: titleExpr == null ? derived : WordPress.pageTitle(titleExpr, derived),
				capability: pageCapability,
				body: body,
				loader: loaded == null ? null : loaded.loader(method.arguments[0].name),
				actions: actions(values.get("actions"), pluginSlug),
				location: WordPress.sourceLocation(position)
			},
			position: bodyExpr.pos
		});
		return marker;
	}

	static function readOptions(bodyExpr:Expr, options:Null<Expr>):Map<String, Expr> {
		final values = new Map<String, Expr>();
		if (options == null || WordPress.isNullLiteral(options)) {
			return values;
		}
		switch options.expr {
			case EObjectDecl(fields):
				for (field in fields) {
					if (OPTIONS.indexOf(field.field) < 0) {
						PluginErrors.UnknownOption.fail("`AdminPage.of` has no option `" + field.field + "`", field.field,
							PluginError.optionChoice(field.field, OPTIONS, "AdminPage.of"), field.expr.pos);
					}
					if (values.exists(field.field)) {
						PluginErrors.OptionTwice.fail("`AdminPage.of` sets `" + field.field + "` twice", field.field, field.expr.pos);
					}
					values.set(field.field, field.expr);
				}
			case _:
				PluginErrors.OptionsNotObject.fail("`AdminPage.of` options are `"
					+ shown(options)
					+ "`, not an object literal",
					"AdminPage.of("
					+ shown(bodyExpr)
					+ ", {capability: ManageOptions})", options.pos);
		}
		return values;
	}

	/** A `Capability` written in place, that some users have and that WordPress checks without an object. */
	static function capability(expression:Expr):String {
		final castAt = WordPress.castPosition(expression);
		final name = castAt != null ? null : WordPress.capabilityInPlace(expression, "The `Capability.custom` name of `AdminPage.of` `capability`");
		if (name == null) {
			PluginErrors.AdminCapabilityNotInPlace.fail("`AdminPage.of` `capability` is `"
				+ shown(expression)
				+ "`, not a `Capability` constant or a `Capability.custom` call written in the call",
				castAt ?? expression.pos);
		}
		final reason = switch RestRules.capabilityRefusal(name) {
			case null: null;
			case EveryUser: "which every user has";
			case NoUser: "which no user has";
			case ObjectCapability | PrimitiveWithoutObject(_): "which is about one post, user or other object, and a page names none";
		};
		if (reason != null) {
			PluginErrors.AdminCapabilityRefused.fail("`AdminPage.of` `capability` is `" + name + "`, " + reason, expression.pos);
		}
		return name;
	}

	/** The page's loader: a private-runtime function that takes settings classes, or nothing, and returns what markup can take. */
	static function loader(expression:Expr):LoadedCall {
		final role = "`AdminPage.of` loader";
		final method = WordPress.staticMethod(expression, role);
		refuseMarkup(method, role, "which cannot read WordPress", expression.pos);
		final settings = WordPress.settingsParameters(method.arguments, role, method.display, "nothing", expression.pos);
		final result = WordPress.loaderResult(method, role + " `" + method.display + "`", expression.pos);
		return {
			display: method.display,
			shown: PluginError.typeText(method.result),
			result: result,
			loader: parameter -> {
				className: method.className,
				methodName: method.methodName,
				attributesName: null,
				settings: settings,
				result: result,
				parameter: parameter,
				location: method.location
			}
		};
	}

	static function refuseMarkup(method:StaticMethod, role:String, why:String, position:Position):Void {
		if (WordPress.inMarkupPackage(method.className)) {
			final pack = WordPress.markupPackage() ?? WordPress.defaultMarkupPackage();
			PluginErrors.CallbackInMarkupPackage.fail(role + " `" + method.display + "` is in the markup package `" + pack + "`, " + why, method.display,
				pack, position);
		}
	}

	/**
		The body: a function of the markup package that returns exactly
		`ServerMarkup` and takes what the loader returns, when the page has
		one, then settings classes.
	**/
	static function pageBody(expression:Expr, method:StaticMethod, loaded:Null<LoadedCall>):PluginHookCallback {
		final role = "`AdminPage.of` body";
		final subject = role + " `" + method.display + "`";
		if (!WordPress.inMarkupPackage(method.className)) {
			final pack = WordPress.markupPackage() ?? WordPress.defaultMarkupPackage();
			PluginErrors.MarkupOutsidePackage.fail(subject + " is outside the markup package `" + pack + "`, whose markup escapes every value it prints",
				method.display, pack, expression.pos);
		}
		if (!WordPress.exactly(method.result, WordPress.isServerMarkup)) {
			PluginErrors.MarkupResultType.fail(subject + " returns `" + PluginError.typeText(method.result) + "`, but the page prints it as HTML as it is",
				method.display, expression.pos);
		}
		final arguments = method.arguments;
		if (loaded == null && arguments.length == 0) {
			PluginErrors.AdminPageBodyTakesNothing.fail(subject + " takes no parameter, which the markup compiler does not support yet", method.display,
				expression.pos);
		}
		if (loaded != null && (arguments.length == 0 || WordPress.isObjectType(arguments[0].t) || arguments[0].opt)) {
			final name = arguments.length == 0 || WordPress.isObjectType(arguments[0].t) ? "data" : arguments[0].name;
			PluginErrors.AdminPageBodyWithoutData.fail(subject + " does not take what `" + loaded.display + "` returns as its first parameter",
				name + ":" + loaded.shown, method.display, expression.pos);
		}
		if (loaded != null) {
			WordPress.takesLoaded(arguments[0], loaded, subject, method.display, expression.pos);
		}
		final rest = loaded == null ? arguments : arguments.slice(1);
		return {
			className: method.className,
			methodName: method.methodName,
			parameters: [],
			settings: WordPress.settingsParameters(rest, role, method.display, loaded == null ? "nothing" : "what `load` returns", expression.pos),
			returnType: HookMarkup,
			location: method.location
		};
	}

	static function actions(expression:Null<Expr>, pluginSlug:String):Array<PluginAdminAction> {
		if (expression == null) {
			return [];
		}
		return switch expression.expr {
			case EArrayDecl(entries): [for (entry in entries) action(entry, pluginSlug)];
			case _:
				PluginErrors.ListNotArrayLiteral.fail("`AdminPage.of` `actions` is `" + shown(expression) + "`, not an array literal", "actions",
					"actions: [Tasks.reschedule]", expression.pos);
		};
	}

	/** One action: a private-runtime function that takes its form class, then settings classes, and returns an `ActionResult`. */
	static function action(expression:Expr, pluginSlug:String):PluginAdminAction {
		final role = "`AdminPage.of` action";
		final method = WordPress.staticMethod(expression, role);
		final subject = role + " `" + method.display + "`";
		refuseMarkup(method, role, "which only renders HTML", expression.pos);
		final parameter = method.arguments[0];
		final owner = switch parameter == null || !WordPress.isObjectType(parameter.t) ? null : Context.follow(parameter.t) {
			case TInst(reference, _): reference.get();
			case _: null;
		};
		if (owner == null || Lambda.exists(WordPress.declaredPages, page -> page.className == WordPress.classPath(parameter.t))) {
			PluginErrors.ActionWithoutForm.fail(subject
				+ (parameter == null ? " takes no parameter" : " takes `"
					+ parameter.name
					+ ":"
					+ PluginError.typeText(parameter.t)
					+ "` first")
				+ ", but the page passes it the form's values as an object of a form class",
				method.display, expression.pos);
		}
		final form = owner.pack.concat([owner.name]).join(".");
		WordPress.requiredParameter(parameter, form, owner.name, subject, "the page always passes the form's values", expression.pos);
		final path = owner.module == form ? form : owner.module + "." + owner.name;
		WordPress.recordClass(macro @:pos(expression.pos) $p{path.split(".")}, FORM_CLASS);
		final other = forms.get(form);
		if (other != null) {
			PluginErrors.FormClassTwice.fail("The actions `" + other + "` and `" + method.display + "` both take the form class `" + form
				+ "`, and a form runs one action",
				method.display, expression.pos);
		}
		final name = PluginPlanRules.classSlug(pluginSlug, form);
		for (sent in forms.keys()) {
			if (PluginPlanRules.classSlug(pluginSlug, sent) == name) {
				PluginErrors.FormClassNameTwice.fail("The form classes `" + sent + "` and `" + form + "` both give their action the name `" + name
					+ "`, which comes from the class name",
					form, "Other" + owner.name, expression.pos);
			}
		}
		forms.set(form, method.display);
		final result = switch Context.follow(method.result) {
			case TAnonymous(_) if (WordPress.exactly(method.result, _ -> true)):
				WordPress.loaderValue(method.result, subject, method.display, null, expression.pos, false);
			case _: null;
		};
		if (result == null
			|| RestRules.responseSignature(result, false) != RestRules.responseSignature(PluginPlanRules.ACTION_RESULT, false)) {
			PluginErrors.ActionResultType.fail(subject + " returns `" + PluginError.quote(PluginError.typeText(method.result))
				+ "`, but the page shows its result as a notice",
				method.display, expression.pos);
		}
		return {
			name: name,
			form: form,
			fields: formFields(owner),
			handler: {
				className: method.className,
				methodName: method.methodName,
				attributesName: parameter.name,
				settings: WordPress.settingsParameters(method.arguments.slice(1), role, method.display, "the form", expression.pos),
				result: PluginPlanRules.ACTION_RESULT,
				parameter: "result",
				location: method.location
			}
		};
	}

	/** The fields of a form class, in declaration order: each `public final`, `String`, `Int` or `Bool`, without a default. */
	static function formFields(owner:ClassType):Array<PluginHookParameter> {
		final fields = owner.fields.get().copy();
		fields.sort((left, right) -> Context.getPosInfos(left.pos).min - Context.getPosInfos(right.pos).min);
		return [
			for (field in fields) {
				if (field.kind.match(FMethod(_))) {
					PluginErrors.RecordClassMember.fail("Form class `" + owner.name + "` has the method `" + field.name + "`, and " + FORM_CLASS.holds,
						field.name, field.pos);
				}
				final subject = "Form field `" + owner.name + "." + field.name + "`";
				final type = WordPress.exactly(field.type, _ -> true) ? WordPress.markupParameterType(field.type) : null;
				final plain = switch field.kind {
					case FVar(AccNormal, AccCtor | AccNever): field.isFinal && field.isPublic;
					case _: false;
				};
				final problem = if (!plain) {
					" is not a `public final` field";
				} else if (type == null) {
					" has type `" + PluginError.typeText(field.type) + "`, which a form cannot send";
				} else if (field.expr() != null) {
					" has a default, but the form always sends the field";
				} else {
					null;
				};
				if (problem != null) {
					PluginErrors.FormFieldShape.fail(subject + problem, "public final " + field.name + ":" + (type ?? HookString) + ";", field.pos);
				}
				if (!PluginPlanRules.validFormField(field.name)) {
					final reason = field.name == "action" ? ", the name under which the form sends its action" : ", which is not a lowercase letter and then letters and digits";
					PluginErrors.FormFieldName.fail(subject + " is named `" + field.name + "`" + reason, field.name,
						field.name == "action" ? "choice" : suggestedField(field.name), field.pos);
				}
				{name: field.name, type: type};
			}
		];
	}

	static function suggestedField(name:String):String {
		final words = PluginPlanRules.noticeName(name).split("-");
		final joined = [for (index => word in words) index == 0 ? word : WordPress.upperFirst(word)].join("");
		return PluginPlanRules.validFormField(joined) ? joined : "value";
	}

	/**
		In the private compile, the plan's form fields against the classes:
		`wordpress-hx-private-forms` holds an entry
		`<form class>=<name>:<type>,...` for each action, separated by `;`. The
		adapter builds the form object from the planned fields in order.
	**/
	public static function checkForms():Void {
		final value = Context.definedValue("wordpress-hx-private-forms");
		if (value == null || value.length == 0) {
			return;
		}
		Context.onAfterTyping(types -> {
			for (entry in value.split(";")) {
				final parts = entry.split("=");
				for (type in types) {
					switch type {
						case TClassDecl(reference) if (reference.get().pack.concat([reference.get().name]).join(".") == parts[0]):
							final declared = PluginPlanRules.formSignature(formFields(reference.get()));
							if (declared != parts[1]) {
								PluginErrors.PlanDiffers.fail("The plugin plan has the fields `" + PluginError.quote(parts[1]) + "` for the form class `"
									+ parts[0] + "`, but it declares `" + PluginError.quote(declared) + "`",
									reference.get().pos);
							}
						case _:
					}
				}
			}
		});
	}

	/** `AdminPage.action`: the target of the form that sends the class `form` names. */
	public static function target(form:Null<Expr>):Expr {
		final position = Context.currentPos();
		final call = "AdminPage.action";
		if (WordPress.isDisplayRequest()) {
			return form == null || WordPress.isNullLiteral(form) ? macro null : macro @:pos(position) {
				$form;
				null;
			};
		}
		WordPress.refuseEmptyCall(call, [form], call + "(Reschedule)");
		final planned = AdminUrlMacros.inMarkup(call,
			position) ? AdminUrlMacros.plannedNames("wordpress-hx-admin-actions", PluginPlanRules.validSlug, position) : null;
		final className = AdminUrlMacros.settingsClass(form, call, planned == null ? "Reschedule" : AdminUrlMacros.plannedExample(planned, "Reschedule"),
			"so the action");
		// Without a plan (the editor's compile, or a field initializer in a stock one), nothing is written.
		final name = planned == null ? "action" : planned.get(className);
		if (name == null) {
			PluginErrors.UnknownFormAction.fail("`"
				+ call
				+ "` names the class `"
				+ className
				+ "`, which no function in the `actions` of an `AdminPage.of` takes",
				WordPress.simpleName(className), form.pos);
		}
		return macro @:pos(position) wordpress.hx.hxx._internal.FormTarget.of($v{name}, $form);
	}

	/** The option values of an `AdminPage.of` call in a display request, each with its type; `actions` entry by entry. */
	static function displayedOptions(options:Null<Expr>):Array<Null<Expr>> {
		final fields = switch options == null ? null : options.expr {
			case EObjectDecl(fields): fields;
			case EDisplay({expr: EObjectDecl(fields)}, _) | EParenthesis({expr: EObjectDecl(fields)}): fields;
			case _: return [options];
		};
		final values:Array<Null<Expr>> = [];
		for (field in fields) {
			final value = field.expr;
			switch [field.field, value.expr] {
				case ["capability", _]:
					values.push(macro @:pos(value.pos) ($value : wordpresshx.WordPress.Capability));
				case ["actions", EArrayDecl(entries)]:
					for (entry in entries) {
						values.push(entry);
					}
				case _:
					values.push(value);
			}
		}
		return values;
	}

	static function shown(expression:Expr):String {
		return PluginError.quote(ExprTools.toString(expression));
	}
}
#end
