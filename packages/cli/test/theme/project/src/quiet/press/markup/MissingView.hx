package quiet.press.markup;

/** A request that found nothing, for `404.php`, with a way back to the front page. */
final class MissingView {
	public static function render(site:Signpost):ServerMarkup {
		return <section class="missing" aria-labelledby="missing-title">
			<h1 id="missing-title" class="missing__title">{tr("Nothing here")}</h1>
			<p class="missing__note">{tr('There is nothing at this address on ${site.name}.')} <a href={site.homeUrl}>{tr("Go to the front page")}</a></p>
			{site.footerMenu}
		</section>;
	}
}
