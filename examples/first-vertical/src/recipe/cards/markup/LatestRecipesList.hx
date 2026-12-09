package recipe.cards.markup;

import recipe.cards.LatestRecipes;
import wordpress.hx.hxx.ServerMarkup;
import wordpresshx.I18n.tr;
import wordpresshx.api.Post;

/**
	The front end of the recipe-cards/latest-recipes block. WordPress calls
	`render` for each page view with the block's attributes and the posts
	that its loader, `Kitchen.newest`, read in the plugin's private runtime.
	Each title is untrusted text, which server HXX escapes as text.
**/
final class LatestRecipesList {
	public static function render(block:LatestRecipes, posts:Array<Post>):ServerMarkup {
		return <section class="latest-recipes">
			<h3 class="latest-recipes__title">{tr("Latest recipes")}</h3>
			<if {posts.length == 0}>
				<p class="latest-recipes__empty">{tr("No recipes yet.")}</p>
			<else>
				<ul class="latest-recipes__list"><for {post in posts}><li class="latest-recipes__item">{post.title}</li></for></ul>
			</if>
		</section>;
	}
}
