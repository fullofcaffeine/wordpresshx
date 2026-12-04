package fixture.settings;

/** A later page: its slug adds `advanced`; one option is named with @:option, and one label comes from the field name. */
@:structInit final class AdvancedSettings {
	@:option("hook_tracer_sign_off") public final signature = "";
	public final showSignature = true;
}
