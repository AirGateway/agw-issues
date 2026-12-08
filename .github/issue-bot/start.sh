#!/usr/bin/env bash
# Decides whether this run works on the issue. If it does, writes Claude's inputs to work/ and claims the issue with
# the claude:working label. Sets proceed=true or proceed=false in $GITHUB_OUTPUT.
# Needs GH_TOKEN, ISSUE, EVENT (event-action, e.g. issues-opened), COMMENTER and BOT_LOGIN in the environment.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

skip() {
  echo "Not working on issue #$ISSUE: $1"
  echo "proceed=false" >>"$GITHUB_OUTPUT"
  exit 0
}

issue=$(gh api "repos/$REPO/issues/$ISSUE")
author=$(jq -r .user.login <<<"$issue")
state=$(jq -r '[.labels[].name | select(startswith("claude:"))] | first // ""' <<<"$issue")
[[ $(jq -r .state <<<"$issue") == open ]] || skip "it is closed"

case $EVENT in
  issues-opened)
    [[ -z $state ]] || skip "it already has $state"
    is_team "$author" || skip "$author is not on the team. A team member can add the claude label to start it."
    ;;
  issue_comment-*)
    [[ $state == claude:needs-info ]] || skip "it is not waiting for an answer"
    is_team "$COMMENTER" || skip "$COMMENTER is not on the team. A team member can add the claude label to go on."
    ;;
  issues-labeled | workflow_dispatch-*)
    # Only people with triage access or more can add labels, so the claude label is a team member's go-ahead.
    [[ $state != claude:working ]] || skip "another run is working on it"
    [[ $state != claude:pr-open ]] || skip "it already has PRs. Remove the claude:pr-open label to run it again."
    ;;
  *) skip "the workflow does not handle $EVENT" ;;
esac

# Claude's inputs: the repos it may change, and the issue with the comments it may trust.
mkdir -p "$WORK"
gh api installation/repositories --paginate --jq '.repositories[] | select(.archived | not) | .name' |
  grep -vx agw-issues | sort >"$WORK/repos.txt"
echo "Repos the bot may change:"
sed 's/^/  /' "$WORK/repos.txt"

{
  printf '# %s\n\n' "$(jq -r .title <<<"$issue")"
  printf 'Issue: %s\nOpened by: %s\n\n' "$(jq -r .html_url <<<"$issue")" "$author"
  jq -r '.body // "(no description)"' <<<"$issue"
  printf '\n\n## Comments\n'
} >"$WORK/issue.md"

# Comments from people outside the team are left out, except the reporter's: a team member approved their issue.
left_out=0
while IFS= read -r c; do
  user=$(jq -r .user.login <<<"$c")
  if [[ $user == "$BOT_LOGIN" || $user == "$author" ]] || is_team "$user"; then
    printf '\n### %s, %s\n\n%s\n' "$user" "$(jq -r .created_at <<<"$c")" "$(jq -r .body <<<"$c")" >>"$WORK/issue.md"
  else
    left_out=$((left_out + 1))
  fi
done < <(gh api "repos/$REPO/issues/$ISSUE/comments" --paginate --jq '.[] | @json')
if ((left_out > 0)); then
  printf '\n(%d comments by people outside the team were left out.)\n' "$left_out" >>"$WORK/issue.md"
fi

# The labels are created here so the repo needs no setup by hand. --force only updates them if they exist.
gh label create claude --repo "$REPO" --force --color 5319e7 --description "Asks the issue bot to work on this issue"
gh label create claude:working --repo "$REPO" --force --color fbca04 --description "The issue bot is working on it"
gh label create claude:pr-open --repo "$REPO" --force --color 0e8a16 --description "The issue bot opened PRs for it"
gh label create claude:needs-info --repo "$REPO" --force --color d93f0b --description "The issue bot is waiting for an answer"
gh label create claude:failed --repo "$REPO" --force --color b60205 --description "The issue bot could not finish it"

set_state claude:working
echo "proceed=true" >>"$GITHUB_OUTPUT"
