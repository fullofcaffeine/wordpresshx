package fixture.theme;

import wordpress.hx.hxx.TemplateTagHtml;

/** The request's values that an archive shows besides its posts. */
typedef ArchivePage = {
	final pagination:TemplateTagHtml;
	final archiveTitle:TemplateTagHtml;
}
