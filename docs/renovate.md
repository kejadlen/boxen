# Renovate

Renovate opens a pull request when a pinned container image has a newer
tag. It covers every host's pinned images. The hosted Mend Renovate
app watches the GitHub mirror, `kejadlen/boxen`, because it can't reach
quire.

## What Renovate reads

`renovate.json` turns off every built-in manager and keeps two regex
managers: one reads the `versions` map in each `host_vars/<host>.yml`,
and the other reads the `versions` attrset in any `.nix` file. Each tag
sits under a comment that names its image:

```yaml
versions:
  # renovate: packageName=pihole/pihole
  pihole: 2026.10.1
```

```nix
versions = {
  # renovate: packageName=docker.io/miniflux/miniflux
  miniflux = "2.3.6";
};
```

To add an image, give its tag the same comment. The tag must be the
whole image tag, which is why ketchup's version carries its `-nix`
suffix. A new host's files are already read, but its bumps need a
`packageRules` entry to get their own branch (see below).

Most images use Renovate's docker versioning. Five don't, and
`packageRules` sets their versioning:

- caddy-kejadlen tags are `<caddy version>-<yyyymmdd>`, so a regex
  orders them by Caddy's version and then the build date, and skips the
  bare `<caddy version>` tags.
- firmament tags are `<date>-<time>-<sha>`, so a regex orders them by
  date and time.
- prusa_exporter uses semver, because docker versioning reads the
  `-rc1` in `2.0.0-rc1` as a variant and would never offer `2.0.0`.
- ketchup tags are `<date>-<sha>-nix`, so a regex orders them by date
  and offers only `-nix` tags.
- calibre-web tags are linuxserver's `<version>-ls<build>`, so a regex
  orders them by version and then build.

Renovate doesn't watch everything with a version:

- pro-tacts and quire run floating tags, so there's nothing to bump.
- The `flake.lock` files and `.terraform.lock.hcl` have no lock file
  updates turned on.
- gamja, the cadvisor overlay, and `bin/mcp-grafana` pin a hash next to
  the version, and Renovate can't compute a new one.

## Branches and cadence

Renovate groups bumps by host, so each pull request is one deploy.
`renovate/<host>` collects a host's minor and patch bumps, titled
`<host>: image tag bumps`, and `renovate/major-<host>` holds its majors
apart, so a major never lands in a routine batch. A new host needs its
own `packageRules` entry with `matchFileNames`, `groupName`, and
`commitMessagePrefix`.

The commit title settings live in `packageRules` because the docker
datasource's defaults override top-level ones.

Renovate opens and adds to branches on Monday mornings, Pacific time.
It waits until a tag is three days old, but only when the registry
reports when the tag was pushed. Docker Hub does, though in practice
only for images written without a `docker.io/` prefix, such as
`pihole/pihole`. Every other tag goes through right away, with a
warning on the Dependency Dashboard. Branches rebase onto `main`
whenever it moves, even outside the schedule.

## Land an update

GitHub is a push mirror of quire, so a pull request merged on GitHub
would split the two histories. Land the update through quire instead:

1. Fetch the branches: `jj git fetch --remote github`.
2. Move `main` to the branch:
   `jj bookmark set main -r renovate/<host>@github`.
3. Push to quire, which pushes `main` on to the mirror.
4. Deploy that host: `just imperishable-night` or
   `just playbook <host>`.

The branch sits on `main`, so step 2 is a fast-forward, and GitHub
marks the pull request merged. Landing a second host before Renovate
rebases it means rebasing that branch onto `main` first. Renovate then
sees the bumps already on `main` and closes the pull request on its
next run.
