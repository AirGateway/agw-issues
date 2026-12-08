#!/usr/bin/env bash
# Runs after Claude, whatever happened to it: finds the PRs opened for the issue, reports on the issue and in Slack,
# and replaces claude:working with the final state label.
# Needs GH_TOKEN, ISSUE and RUN_URL in the environment, and SLACK_WEBHOOK_URL to post to Slack.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

# Slack reads &, < and > as markup.
esc() { sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' <<<"$1"; }

slack() {
  if [[ -z ${SLACK_WEBHOOK_URL:-} ]]; then
    echo "SLACK_WEBHOOK_URL is not set, so nothing is posted to Slack"
    return
  fi
  jq -n --arg text "$1" '{text: $text}' |
    curl -fsS -X POST -H 'Content-type: application/json' --data @- "$SLACK_WEBHOOK_URL" >/dev/null ||
    echo "::warning::Posting to Slack failed"
}

issue=$(gh api "repos/$REPO/issues/$ISSUE")
title=$(jq -r .title <<<"$issue")
author=$(jq -r .user.login <<<"$issue")
issue_link="<$(jq -r .html_url <<<"$issue")|agw-issues#$ISSUE: $(esc "$title")>"

# The PRs are found by their branch name rather than taken from Claude's result, so a run that stopped halfway still
# reports the PRs it opened.
prs=$(while read -r repo; do
  gh pr list --repo "AirGateway/$repo" --head "claude/issue-$ISSUE" --state open --json number,title,url \
    --jq ".[] | . + {repo: \"$repo\"}"
done <"$WORK/repos.txt" | jq -s .)

result='{}'
if jq -e 'type == "object"' "$WORK/result.json" >/dev/null 2>&1; then
  result=$(cat "$WORK/result.json")
fi
status=$(jq -r '.status // ""' <<<"$result")
summary=$(jq -r '.summary // ""' <<<"$result")

if (($(jq length <<<"$prs") > 0)); then
  set_state claude:pr-open
  unfinished=""
  if [[ $status != done ]]; then
    unfinished=$'\n\n'"The run stopped before it finished, so these PRs may not be the whole fix."
  fi
  comment "$(printf 'I opened these pull requests for this issue. They stay drafts until someone on the team has reviewed them.\n\n%s%s' \
    "$(jq -r '.[] | "- [\(.repo)#\(.number)](\(.url)): \(.title)"' <<<"$prs")" "$unfinished")"
  slack "$(printf 'PRs for %s\n%s%s%s' "$issue_link" \
    "$(jq -r '.[] | "• <\(.url)|\(.repo)#\(.number)> \(.title | gsub("&"; "&amp;") | gsub("<"; "&lt;") | gsub(">"; "&gt;"))"' <<<"$prs")" \
    "${summary:+$'\n\n'$(esc "$summary")}" "$unfinished")"

elif [[ $status == needs-info ]] && jq -e '(.questions // []) | length > 0' <<<"$result" >/dev/null; then
  set_state claude:needs-info
  if is_team "$author"; then
    next="Reply in a comment and I'll go on."
  else
    next="Reply in a comment, and someone on the team will start me again."
  fi
  comment "$(printf 'I need more information before I can work on this.\n\n%s%s\n\n%s' \
    "${summary:+$summary$'\n\n'}" "$(jq -r '.questions | to_entries[] | "\(.key + 1). \(.value)"' <<<"$result")" "$next")"

else
  set_state claude:failed
  reason=${summary:-The run stopped before it finished.}
  comment "$(printf "I couldn't finish this issue. %s\n\nSomeone on the team can check the [run log](%s) and start me again by adding the \`claude\` label (remove it first if it's already there)." \
    "$reason" "$RUN_URL")"
  slack "$(printf 'The issue bot could not finish %s. %s <%s|Run log>' "$issue_link" "$(esc "$reason")" "$RUN_URL")"
fi
