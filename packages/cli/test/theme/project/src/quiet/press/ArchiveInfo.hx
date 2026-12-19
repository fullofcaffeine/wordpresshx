package quiet.press;

import wordpress.hx.hxx.TemplateTagHtml;

/** The request's values that an archive shows besides its posts. */
typedef ArchiveInfo = {
	final archiveTitle:TemplateTagHtml;
	final pagination:TemplateTagHtml;
}
