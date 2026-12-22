# Postman collections

`material-gitlab.postman_collection.json` is the master collection. Import it in Postman, then set
two collection variables:

- `baseUrl`: the address Material GitLab Host shows, for example `http://localhost:8929`.
- `token`: a GitLab personal access token. Leave it empty for the health checks.

## Categories

| Category | HTTP API | Collection |
| --- | --- | --- |
| GitLab instance (health checks, REST API v4) | Yes | Folders in the master collection |
| Material GitLab Host | No HTTP API; it talks to its own window over Electron IPC | Not applicable |
| GitLab Instant | No HTTP API; it only reads `/-/readiness` (in the master collection) | Not applicable |
| Pages site | Static files only | Not applicable |
| Appliance image | Serves the same GitLab as above | Same master collection |

The token is a secret: keep it in Postman's current value, never in the exported file.
