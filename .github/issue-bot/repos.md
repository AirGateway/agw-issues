# AirGateway repos

What each repo does, for deciding where a fix belongs. The bot can change only the repos the airgateway-bug-fixer
GitHub App is installed on, which each run lists in `work/repos.txt`. For a repo not described here, read its README.

PRs go into `release`, the branch most fixes are merged into. It is promoted to `master` and `sandbox` afterwards.

## Go

All use Go 1.26 and most use [mise](https://mise.jdx.dev/) as task runner (`mise.toml`).

- **agw-api-v2**: the NDC JSON API v2, the airline connector API that succeeds ndc-json-api. Three entry points: the
  API server (`ndcjsonapiv2`), an order-status scheduler cronjob (`orderstatus`) and a currency rates importer
  (`currencyrates`). Uses requesterv2, hub-api-v2 and agw-tracer-v2/client as libraries.
- **agw-requester-v2** (module `github.com/AirGateway/requesterv2`): a library, not deployed on its own. Sends requests
  to the airline providers and handles their responses: provider config and credentials, authentication, transforming
  requests into the provider's format, and the HTTP calls. Used by agw-api-v2, which ships it to production.
- **hub-api-v2**: the Hub API v2, on PostgreSQL with sqlc. Tests run with `mise run test` and need the database from
  its Docker setup. Also used as a library by agw-api-v2, agw-requester-v2, agw-tasks and ndc-json-api.
- **agw-tasks**: background jobs triggered by events in the system or by a schedule, queued with River. Uses
  hub-api-v2 and ndc-json-api as libraries.
- **agw-tracer-v2**: the tracing backend on ClickHouse, replacing `tracer` and `tracer-sidecar`. Its `client` module
  (`github.com/AirGateway/agw-tracer-v2/client`) is used by agw-api-v2 and agw-requester-v2.
- **ndc-json-api**: the NDC JSON API v1, still in production next to agw-api-v2. Built with Goa: after changing the
  design in `common/api/v1_2/design`, regenerate with `cd common && ./goagen.sh`. Uses hub-api-v2 and `tracer`.

## Frontends (Angular, npm)

- **bookingpad-app**: BookingPad, the agent desktop for searching, booking and managing airline orders.
- **agw-tracer-frontend-v2**: the UI for agw-tracer-v2.

## Library pins

Libraries are pinned by commit (pseudo-version) in the `go.mod` of the repos that use them:

| Library | Used by |
|---|---|
| hub-api-v2 | agw-api-v2, agw-requester-v2, agw-tasks, ndc-json-api |
| requesterv2 (agw-requester-v2) | agw-api-v2 |
| agw-tracer-v2/client | agw-api-v2, agw-requester-v2 |
| ndc-json-api | agw-tasks |

A fix in a library reaches production only once the repo that uses it moves its pin. See "Changes across repos" in
`instructions.md`.
