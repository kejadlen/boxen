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

The key becomes the commit title's scope, so a bump lands as
`pihole: 2026.12.0`. That matches the commits written by hand. To add
an image, give its tag the same comment; a new host's files are already
covered. The tag must be the whole image tag, which is why papra's
version carries its `-rootless` variant.

Most images use Renovate's docker versioning. Four don't, and
`packageRules` sets their versioning:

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
- caddy-kejadlen and soju are images rebuilt by hand, so bumping them is
  part of that rebuild.
- The `flake.lock` files and `.terraform.lock.hcl` have no lock file
  updates turned on.
- gamja, the cadvisor overlay, and `bin/mcp-grafana` pin a hash next to
  the version, and Renovate can't compute a new one.

## Land an update

GitHub is a push mirror of quire, so a pull request merged on GitHub
would split the two histories. Land the update through quire instead:

1. Fetch the branch: `jj git fetch --remote github`.
2. Move `main` to the Renovate commit, rebasing it onto `main` first if
   it's behind.
3. Push to quire, which pushes `main` on to the mirror.

If the commit kept its hash, GitHub marks the pull request merged. If
it was rebased, Renovate sees the bump already on `main` and closes the
pull request on its next run.

Renovate only edits the version. Deploying it is still a playbook run
or, on a NixOS host, a rebuild.
