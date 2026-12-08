# Shared by start.sh and finish.sh. Expects GH_TOKEN (the App's token) and ISSUE in the environment.

REPO=AirGateway/agw-issues
WORK=work

# A team member is anyone with write access to agw-issues (every AirGateway member has it through the org's base
# permission). author_association can't be used for this: it says CONTRIBUTOR for members whose org membership is
# private. An API error stops the run rather than treating the person as an outsider.
declare -A TEAM_CACHE=()
is_team() {
  local user=$1 perm
  [[ $user != *'[bot]' ]] || return 1
  if [[ -z ${TEAM_CACHE[$user]+set} ]]; then
    perm=$(gh api "repos/$REPO/collaborators/$user/permission" --jq .permission) || {
      echo "::error::Could not check the access of $user to $REPO"
      exit 1
    }
    TEAM_CACHE[$user]=$perm
  fi
  [[ ${TEAM_CACHE[$user]} == admin || ${TEAM_CACHE[$user]} == write ]]
}

# The issue's state is at most one claude:* label. Prints it, or nothing when the bot hasn't touched the issue.
issue_state() {
  gh api "repos/$REPO/issues/$ISSUE" --jq '[.labels[].name | select(startswith("claude:"))] | first // ""'
}

# Replaces the issue's claude:* label with $1 and leaves every other label as it is.
set_state() {
  local keep
  keep=$(gh api "repos/$REPO/issues/$ISSUE" --jq '[.labels[].name | select(startswith("claude:") | not)]')
  jq -n --argjson keep "$keep" --arg new "$1" '{labels: ($keep + [$new])}' |
    gh api -X PUT "repos/$REPO/issues/$ISSUE/labels" --input - >/dev/null
}

comment() {
  gh issue comment "$ISSUE" --repo "$REPO" --body "$1" >/dev/null
}
