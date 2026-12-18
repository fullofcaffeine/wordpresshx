package negative;

import fixture.notices.Sync;
import wordpresshx.WordPress;

/** A notice declared outside `notices` would never show. */
final class NoticeOutsideList {
	public static final welcome = AdminNotice.of(Sync.welcome);
}
