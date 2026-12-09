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
mac_users='/Us''ers\\*/'
linux_home='/ho''me\\*/'
mac_temp='/var\\*/fol''ders\\*/'
mac_private_temp='/private\\*/var\\*/fol''ders\\*/'
windows_users='[A-Za-z]:[\\/]+[Uu]s''ers[\\/]+'
absolute_local_pattern="(${mac_users}[^[:space:]\"'<>]+|${linux_home}[^[:space:]\"'<>]+|${mac_temp}[^[:space:]\"'<>]+|${mac_private_temp}[^[:space:]\"'<>]+|${windows_users}[^[:space:]\"'<>]+)"
