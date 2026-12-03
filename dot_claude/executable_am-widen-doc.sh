#!/bin/sh
# Widen answer-me-with-html's doc template to the sheet template's width.
#
# The doc template is fixed at 916px and has no setting for it, so this
# patches the bundled am.mjs in the plugin cache. A plugin update replaces
# that file, so this runs as a SessionStart hook and re-applies the patch
# to every cached version. Idempotent and silent; a no-op where the plugin
# is not installed or the rule has changed.
#
# Remove once upstream ships a width control:
# https://github.com/QingYunA/answer-me-with-html/issues/445 (PR #453)

cache="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/plugins/cache/answer-me-with-html"
[ -d "$cache" ] || exit 0

find "$cache" -name am.mjs -path '*/scripts/*' 2>/dev/null | while IFS= read -r f; do
  grep -q '\.am-doc { max-width: 916px;' "$f" || continue
  sed -i '' 's/\.am-doc { max-width: 916px;/.am-doc { max-width: 1680px;/' "$f" 2>/dev/null ||
    sed -i 's/\.am-doc { max-width: 916px;/.am-doc { max-width: 1680px;/' "$f"
done
exit 0
