package corner.shop.editor;

final class OfferListEditor {
	public static function edit(props:EditProps<OfferList>):BrowserNode {
		final attributes = props.attributes;
		return <div {...BlockProps.edit({})}>
			<p ariaLive="polite">{tr('Weekly offers: ${attributes.count}')}</p>
			<Button onClick={_ -> EditAttributes.set(props, {count: attributes.count + 1})}>{tr("Show one more")}</Button>
		</div>;
	}
}
