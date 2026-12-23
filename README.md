# homelab-gitops

Arcane deploys Docker Compose applications on a Raspberry Pi 4 and a GMK G3.
Both hosts run Caddy and Pi-hole with Unbound. OpenTofu manages Arcane's
configuration and reads secrets from Infisical.

## Deployment model

Run the [Pi manager](hosts/6194cicero-raspberrypi/arcane/compose.yml) and
[GMK agent](hosts/6194cicero-gmk-g3/arcane-agent/compose.yml) manually with
Docker Compose. Each has its own LinuxServer socket proxy. Keep both out of
the application inventories. The agent opens an outbound tunnel to the manager
with `ARCANE_AGENT_TRANSPORT=auto`. Its health check is local, so confirm GMK
is **Online** in Arcane to verify the connection.

The manager's Compose file records the Pi's shared `caddy-net` bridge settings.
The manager and other services on that bridge use `external: true`, so the
network must already exist. Preserve it when recreating containers. On GMK,
Caddy owns its own `caddy-net`.

The [Arcane OpenTofu root](opentofu/arcane/) manages GMK registration,
settings on both hosts, the Git repository, application syncs, registry
credentials and the [Compose template](templates/arcane/standard-compose.yml).
Each sync maps a `host/app` key to a Compose file in the
[Pi inventory](opentofu/arcane/stacks.6194cicero-raspberrypi.tofu) or
[GMK inventory](opentofu/arcane/stacks.6194cicero-gmk-g3.tofu).

## Repository structure

| Path | Purpose |
| --- | --- |
| `hosts/` | Per-host Compose files and Docker daemon configuration |
| `opentofu/arcane/` | Active application and environment management |
| `templates/arcane/` | Reusable Compose template managed through OpenTofu |
| `opentofu/aws/iam-roles-anywhere/` | AWS authentication infrastructure |
| `opentofu/bootstrap/state-backend/` | Shared S3 state bucket ownership |
| `opentofu/backends/` | Non-secret partial backend configuration |
| `Dockerfiles/` | Custom image definitions |
| `ansible/` | Host bootstrap playbooks |
| `.github/` | Dependency updates, image scanning and notifications |

## OpenTofu

Install OpenTofu 1.13 or later and `just`. Configure AWS access to the shared
state bucket and authenticate to Infisical. Use the
[example inputs](opentofu/arcane/terraform.tfvars.example) as a guide for an
ignored `opentofu/arcane/local.auto.tfvars`. Keep `gmk_environment_enabled`
and `gmk_settings_enabled` set to `true` for the registered, online agent.

Run these checks from the repository root.

```shell
just fmt
just init arcane
just validate arcane
just plan arcane
```

Review the plan before running `just apply arcane`. A Compose-only change to
an existing project normally needs just a Git sync and a deployment in Arcane.

The same recipes accept [`aws/iam-roles-anywhere`](opentofu/aws/iam-roles-anywhere/README.md)
and [`bootstrap/state-backend`](opentofu/bootstrap/state-backend/README.md).
The latter owns the shared S3 bucket. All three roots use
`opentofu/backends/homelab.s3.tfbackend` with separate state keys.
Arcane uses `arcane/terraform.tfstate`.

## Application updates

Renovate proposes pinned image updates through pull requests. Arcane's automatic
image updates and image watchers are disabled on both hosts. Active projects
poll `main` every 60 minutes by default. Automatic pulls and redeploys after
sync are disabled. After a merge, verify the sync and deploy the changed project
in Arcane. Keep GMK's `volume-backup` experiment stopped. It tracks a separate
branch with automatic sync disabled.

To add an application, commit `hosts/<host>/<app>/compose.yml`
and add the matching inventory entry. Check the entry's `compose_path` and
make sure the file exists on the selected branch before applying the plan.

## Infisical

| Folder | Contents |
| --- | --- |
| `/opentofu/arcane` | `arcane_endpoint` ending in `/api`, `arcane_api_key` and optional `git_token` or `git_ssh_key` |
| `/opentofu/arcane/dockerhub-registry-tokens` | Registry tokens named after the keys in `dockerhub_registries` |
| `/hosts/<host>/<app>` | Application environment values, keyed by the inventory entry when Infisical is enabled |
| `/hosts/6194cicero-raspberrypi/arcane` | Manager bootstrap values, including `APP_URL` and `ENCRYPTION_KEY` |
| `/hosts/6194cicero-gmk-g3/arcane-agent` | Agent bootstrap values, including `AGENT_TOKEN` and `ENCRYPTION_KEY` |

The [Arcane provider](https://github.com/HellsCrimson/terraform-provider-arcane/blob/v2.1.0/internal/sdkclient/client.go#L804-L818)
reads authentication settings even when refreshing a single environment.
[Arcane requires global admin access](https://github.com/getarcaneapp/arcane/blob/v3.4.2/backend/internal/settings/module.go#L117-L125)
for that read, so the API key needs that access.

- **Application secrets** — Git polling does not read Infisical. Plan and apply
  the change in OpenTofu, then redeploy the affected project in Arcane. The
  Pi's `wireguard-ls` uses the `wireguard-ls` secret folder even though its
  Compose directory is `wireguard`.
- **Git and registry credentials** — When rotating a credential, increment
  `repository_credential_version` or the registry's `credential_version` in
  local inputs before planning. Also bump the registry version if its URL changes.
- **Manager and agent** — Refresh the bootstrap environment on the host and
  run `docker compose up -d --wait` in its Compose directory. Preserve each
  service's encryption key and data volume.

Protect OpenTofu state, Arcane project files and backups. Never commit
credentials or generated environment files.
