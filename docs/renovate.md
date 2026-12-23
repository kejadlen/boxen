# Renovate

Renovate opens a pull request when a pinned container image has a newer
tag. It covers only the images on mountain-of-faith for now. The hosted
Mend Renovate app watches the GitHub mirror, `kejadlen/boxen`, because
it can't reach quire.

## What Renovate reads

`renovate.json` turns off every built-in manager and keeps one regex
manager, which reads `host_vars/mountain-of-faith.yml`. Each tag in the
host's `versions` map sits under a comment that names its image:

```yaml
versions:
  # renovate: packageName=pihole/pihole
  pihole: 2026.10.1
```

The key becomes the commit title's scope, so a bump lands as
`pihole: 2026.12.0`. That matches the commits written by hand. To add
an image, give its tag the same comment. To add a host, add its
`host_vars` file to the manager's `managerFilePatterns`.

Most images use Renovate's docker versioning. Two don't, and
`packageRules` sets their versioning:

- firmament tags are `<date>-<time>-<sha>`, so a regex orders them by
  date and time.
- prusa_exporter uses semver, because docker versioning reads the
  `-rc1` in `2.0.0-rc1` as a variant and would never offer `2.0.0`.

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

Renovate only edits the version. Deploying it is still a playbook run.
