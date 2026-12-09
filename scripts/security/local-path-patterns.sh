# Machine-local path patterns (POSIX extended regular expressions), shared by
# scripts/lint/local-path-guard-staged.sh, scripts/security/run-local-path-audit.sh
# and scripts/security/scan-beads-decoded-state.sh. Source this file; do not run it.
#
# Each literal is split so that this file does not contain the paths it refuses.
#
# A path often appears in an escaped form. JSON writes each backslash as two,
# PHP's json_encode writes each slash as "\/", and a path copied from such output
# into a JSON file, a string literal or a Beads note gains one more layer. So a
# Windows separator is any run of backslashes or slashes, and in the other
# prefixes a slash may follow any number of backslashes. Windows folder names
# ignore case, so the Windows users folder also matches with a lowercase u.
#
# A URL whose host is literally users or home names no machine. Right after the
# drive colon a Windows path has backslashes or one slash, never the two slashes
# of a URL, so the Windows prefix does not match "http://users/". (A rule about
# the character before the drive letter would miss a path at the start of a
# line in a Beads note, where JSON writes the line break as \n.) The other
# prefixes start with a slash, which is the second slash of a URL when the two
# characters before it are a colon and a slash. POSIX patterns cannot look
# behind, so those prefixes must follow an allowed context: the start of a line
# (with at most one slash first), a character other than a slash, or a slash
# that does not follow a colon. A file URL ("file:///" and a path) is still
# refused.
mac_users='/Us''ers\\*/'
linux_home='/ho''me\\*/'
mac_temp='/var\\*/fol''ders\\*/'
mac_private_temp='/private\\*/var\\*/fol''ders\\*/'
windows_users='[A-Za-z]:\\*[\\/][Uu]s''ers[\\/]+'

unix_path_context='(^/?|[^/]|[^:]/)'

# local_prefix_pattern has exactly three groups: the whole prefix with its
# context, the context, and the Unix prefix. The Beads scan's elision rule
# counts on that. Listing every context and prefix pair as its own alternative
# would need no inner group, but makes git log -G about three times slower.
local_prefix_pattern="(${unix_path_context}(${mac_private_temp}|${mac_temp}|${mac_users}|${linux_home})|${windows_users})"
absolute_local_pattern="${local_prefix_pattern}[^[:space:]\"'<>]+"
