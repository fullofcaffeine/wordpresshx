package server_hxx;

import wordpress.hx.hxx.ServerMarkup;
import wordpress.hx.output.Url;

class Main {
	public static function main():Void {}

	public static function render(topics:Array<String>):ServerMarkup {
		return <form action={Url.literal("/search")}>
			<label>Year <input type="text" name="year"/></label>
			<for {topic in topics}>
				<if {topic != ""}>
					<input type="checkbox" name="topic" value={topic}/>
				</if>
			</for>
		</form>;
	}
}
