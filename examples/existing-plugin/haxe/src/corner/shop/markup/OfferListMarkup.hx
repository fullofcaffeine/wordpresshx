package corner.shop.markup;

final class OfferListMarkup {
	public static function render(block:OfferList, offers:Array<OfferRow>, settings:OfferSettings):ServerMarkup {
		return <section>
			<h2>{settings.heading}</h2>
			<if {offers.length == 0}>
				<p>{tr("No offers this week.")}</p>
			<else>
				<ul><for {offer in offers}><li>{offer.title}: {offer.price}</li></for></ul>
			</if>
		</section>;
	}
}
