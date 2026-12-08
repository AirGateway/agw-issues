# Issue bot

A GitHub Actions workflow ([issue-bot.yml](../workflows/issue-bot.yml)) that works on the issues in this repo. For each
issue, Claude finds the code repos involved, fixes the issue on a branch `claude/issue-<number>` in each, and opens
draft PRs into `release`. The workflow then links the PRs on the issue and posts them in Slack. Nothing is merged
without a review.

## When it runs

- **An issue opened by someone on the team** (anyone with write access to this repo, which every AirGateway member
  has) starts it right away.
- **An issue opened by anyone else** waits until a team member adds the `claude` label. agw-issues is public, so
  without this anyone on GitHub could make the bot run commands next to our private code.
- **An answer to the bot's questions**, when a team member comments on an issue labeled `claude:needs-info`, starts it
  again.

## Labels

The bot keeps one `claude:*` label on each issue it works on. The label is what stops it from working on an issue
twice.

| Label | Meaning | To run the bot again |
|---|---|---|
| `claude:working` | A run is working on it. | Wait for it. If no run is going (Actions tab), remove the label. |
| `claude:pr-open` | It opened PRs, listed in a comment. | Remove the label, then add `claude`. |
| `claude:needs-info` | It asked questions in a comment. | Answer in a comment. Or add `claude`. |
| `claude:failed` | It couldn't finish. The comment links the run log. | Add `claude`, removing it first if it's there. |

A run can also be started from the Actions tab: Issue bot → Run workflow, with the issue number.

## Files

- [instructions.md](instructions.md): what Claude is told to do on every run. Edit it to change how the bot works.
- [repos.md](repos.md): what each code repo does and how they depend on each other, for picking the right repos.
- [start.sh](start.sh): decides whether a run goes ahead, claims the issue and prepares Claude's inputs.
- [finish.sh](finish.sh): finds the PRs, comments on the issue, posts in Slack and sets the final label.

## Setup

- **GitHub App** `airgateway-bug-fixer`: its token lets the bot clone, push and open PRs in the code repos. The repos
  it's installed on are the repos the bot may change, so adding or removing a repo there is all it takes. A Go repo
  also needs the repos it imports to be in the list, or it won't build.
- **Secrets** in this repo: `APP_PRIVATE_KEY` (the App's private key), `CLAUDE_CODE_OAUTH_TOKEN` (from
  `claude setup-token`, uses a Claude subscription) and `SLACK_WEBHOOK_URL`.
- When the Claude token expires, runs fail at the Claude step. Run `claude setup-token` again and replace the secret.
