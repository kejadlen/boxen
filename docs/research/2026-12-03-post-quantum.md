# Post-quantum exposure

An inventory of where boxen relies on 256-bit elliptic curves, prompted
by the NSA's 1 December 2026 advisory pushing an immediate move to
post-quantum cryptography. The outcome is that only one item is urgent:
the sops files in the public GitHub mirror. Everything else is either
already hybrid, waiting on a vendor, or can ride along with work that's
already planned.

## What the advisory asks

[Filippo Valsorda's reading][filippo] is the basis here. The advisory
amounts to "get off 256-bit elliptic curves": P-256 and X25519/Ed25519
alike. It doesn't say they're broken. Key exchange comes first, because
ciphertext recorded today can be decrypted once the attack works. That
is harvest-now-decrypt-later. Signatures can't be harvested, so they
matter only if the attack becomes practical while a key is still in
use. Filippo suspects the attack is classical rather than quantum, but
that's his inference and not something the advisory says. The advisory
names no deadline, and the stopgaps it accepts are RSA-3072 and P-384.

[filippo]: https://words.filippo.io/nsa-advisory/

## A second reading

[Symbolic Software's response][symbolic] reads the same announcements
more conservatively. The joint statement says that AI companies disclosed
discoveries affecting deployed cryptography, and also that these don't
"present an immediate and widespread threat". It names no primitive,
parameter set, or attack cost. The NSA's technical advisory still
accepts P-384 and RSA-3072 under CNSA 1.0, and the NSA's preference for
P-384 over 256-bit curves dates from 2021, when the stated reason was
interoperability. Symbolic finds no evidence in the documents of an
advance against the elliptic-curve discrete logarithm problem, and
wouldn't revise Ed25519's classical security. The UK's NCSC said on
1 December that Anthropic's recently published lattice cryptanalysis
result has prohibitive practical costs, and it reaffirmed ML-KEM and
ML-DSA.

The two readings agree on what to do first: harvest-now-decrypt-later is
the reason to move key exchange now, whatever the attack turns out to
be. They differ on signatures. Filippo's reading makes P-384 a sensible
stopgap. Symbolic's reading gives no reason to leave 256-bit curves for
signatures before post-quantum ones are ready. The outcome below holds
under either reading, because its P-384 steps are optional or come free
with other work.

Symbolic's recommendations add the following points that bear on boxen:

- **Prefer hybrid key establishment.** The classical half hedges against
  a weakness in the newer post-quantum half. age's `age1pq1…`
  recipients, OpenSSH's `mlkem768x25519-sha256`, Go's X25519MLKEM768,
  and Tailscale's ML-KEM handshake are all hybrids.
- **Measure what's negotiated, not one handshake.** A successful hybrid
  handshake shows only that one client and server negotiated it. Other
  clients can still fall back to classical key exchange.
- **Response time is the variable you control.** Post-quantum algorithms
  defend against known quantum attacks, not against mathematical
  discovery in general. For boxen, that time is how quickly the
  committed secrets can be rotated. The list of still-valid secrets in
  the open questions is what sets it.
- **Don't add vulnerabilities while migrating.** Use upstream
  constructions in maintained tools rather than anything bespoke. Every
  fix below does.
- **Leave symmetric cryptography alone.** AES-256 stays a conservative
  choice, which covers OpenTofu state and restic's repository
  encryption.

[symbolic]: https://symbolic.software/blog/2026-12-02-post-quantum-transition/

[Soatok][soatok] comes down between the two. Filippo's conclusion about
256-bit curves "is not a consensus opinion of the cryptography
community", although other notable cryptographers share it. The experts
do agree that moving to ML-KEM and ML-DSA should be a top priority, and
Soatok's advice is to do it "calmly but deliberately", whichever reading
is right. Soatok also defers to assessments of Anthropic's lattice
result by CIRG and Trail of Bits. Both say to continue the transition,
and CIRG adds that the attack "falls far short of compromising the
current NIST standards". On hybrids, Soatok calls hybrid KEMs optional
and says hybrid or composite signatures aren't worth adding complexity
for, unless a tool already uses them. [isitpostquantum][isitpq] tracks
which software supports post-quantum algorithms, which may help with the
version questions below.

[soatok]: https://soatok.blog/2026/12/02/rumors-will-metastasize/
[isitpq]: https://github.com/hannob/isitpostquantum

## Inventory

The following table lists each place a 256-bit curve protects
something, as of 3 December 2026:

| Where | Today | Harvestable | Fix | Blocked on |
|---|---|---|---|---|
| sops files in git | X25519 age recipients | Yes, and already public | PQ age recipients, then rotate every live secret | Nothing |
| SSH key exchange | Hybrid since OpenSSH 9.0, ML-KEM since 10.0 | Only if a host is older than 9.0 | Upgrade that host | Host versions unknown |
| SSH authentication | Ed25519 keys in 1Password | No | `ssh-mldsa44-ed25519` keys | 1Password, OpenSSH 10.6 on hosts |
| Caddy internal root CA | ECDSA P-256, expires 2034 | No | P-384 root, issued with name constraints | Nothing |
| Public TLS key exchange | X25519MLKEM768, via Go's defaults | No | None needed | Not verified on the wire |
| Public TLS certificates | Caddy's default key type | No | `key_type p384` | Nothing, if wanted |
| Tailscale (WireGuard) | Curve25519 Noise, ML-KEM-768 from 1.106.3 | Until every node upgrades | Upgrade clients | Tailscale's peer requirements |

OpenTofu state is encrypted with AES-256-GCM under a key that stays in
1Password. Symmetric 256-bit keys aren't affected.

## Secrets in the public repository

The `kejadlen/boxen` GitHub mirror is public, and it carries
`host_vars/*.sops.yml` and `imperishable-night/secrets.sops.yml`. Each
value is encrypted with a data key that's wrapped to X25519 age
recipients ([secrets](../secrets.md)). Anyone may already hold a copy
of every version in history. Switching recipients protects only new
ciphertext. So the fix has two parts: re-encrypt to post-quantum
recipients, then rotate every secret value that has ever been committed
and is still valid.

Support exists across the toolchain. The pieces are as follows:

- age v1.3.0 added hybrid ML-KEM-768 + X25519 recipients (`age1pq1…`,
  identities `AGE-SECRET-KEY-PQ-1…`). v1.4.0 (1 December 2026) makes
  them the `age-keygen` default and warns on any non-PQ key.
  ([releases][age-releases])
- sops 3.12.0 added "Age: support hybrid post-quantum identities".
  ([changelog][sops-changelog])
- sops-nix's `master` requires sops v3.13.3 and age v1.3.1
  ([go.mod][sops-nix-gomod]). That should decrypt a PQ identity from
  `sops.age.keyFile`, though the README doesn't say so and nobody has
  tested it here.

[age-releases]: https://github.com/FiloSottile/age/releases
[sops-changelog]: https://github.com/getsops/sops/blob/main/CHANGELOG.md
[sops-nix-gomod]: https://github.com/Mic92/sops-nix/blob/master/go.mod

The host recipients need more work. imperishable-night and
legacy-of-lunatic-kingdom get their age keys from `ssh-to-age`, which
converts an Ed25519 SSH host key to an X25519 age key. That conversion
can never yield a post-quantum key. Each host would need its own age
identity on disk instead, at `sops.age.keyFile` or with
`sops.age.generateKey`. That changes what [secrets](../secrets.md) says
about the host's file surviving only as long as its SSH key does. The
new key file needs backing up the same way the host key is today.

Making the GitHub mirror private stops anyone new from copying the
files. It doesn't undo copies already made, so it doesn't replace
rotation.

## SSH

OpenSSH has used `mlkem768x25519-sha256` for key exchange by default
since 10.0 ([release notes][openssh-10.0]). From 9.0 the default was
`sntrup761x25519-sha512`, also a post-quantum hybrid, though not one
CNSA 2.0 approves. Any host at 9.0 or later is therefore safe against
harvest-now-decrypt-later for sessions with a modern client.
imperishable-night tracks `nixos-26.05`, and legacy-of-lunatic-kingdom
runs Debian trixie, which should ship 10.0. mountain-of-faith and
hopeless-masquerade are Raspberry Pis whose OpenSSH versions need
checking.

OpenSSH 10.6 enables the hybrid `ssh-mldsa44-ed25519` signature
algorithm ([release notes][openssh-10.6]). Moving authentication to it
requires the following:

- OpenSSH 10.6 on every host that accepts the key.
- An agent that can hold the key. The keys live in 1Password. 1Password
  supports ML-DSA for passkeys, but no announcement says its SSH agent
  supports it. An open [community request][1p-request] asks for it.
- Support at GitHub and on quire's host for any key used there.

Authentication isn't harvestable, so this can wait for 1Password.
`ssh-mldsa44-ed25519` is a hybrid signature, which Soatok advises against
adopting for its own sake. OpenSSH offers it as its post-quantum key
type, though, so using it adds no complexity that boxen builds itself.

GitHub's side is covered by a [post on bauer.codes][bauer]. GitHub has
offered `mlkem768x25519-sha256` since 22 September 2026, so pushes from
a current client already use hybrid key exchange. GitHub offers no
post-quantum authentication, and the post's stopgap for user keys is
RSA-3072 or P-384. That stopgap follows Filippo's reading. Under
Symbolic's reading, an Ed25519 key can wait for `ssh-mldsa44-ed25519`
like the others. To see what a session negotiated, run `ssh -v -o
ControlPath=none -T git@github.com` and look for the `kex: algorithm`
and `Server accepts key` lines.

[openssh-10.0]: https://www.openssh.org/txt/release-10.0
[openssh-10.6]: https://www.openssh.org/txt/release-10.6
[1p-request]: https://www.1password.community/developers-69/feature-request-post-quantum-ssh-key-support-ml-dsa-26388
[bauer]: https://bauer.codes/post/2026/12/post-quantum-github-ssh/

## Caddy's internal root CA

`modules/nixos/caddy-root.crt` is an ECDSA P-256 root that's valid until
2034. imperishable-night's containers, hopeless-masquerade's Vector,
journal-upload, and `bin/record-deploy` all trust it. Caddy's `pki`
options don't include a key type for the CA it generates
([global options][caddy-options]). The global `key_type` covers only
the certificates Caddy issues. A P-384 root means generating one
outside Caddy and handing it over through the `root { cert … key … }`
block.

That matches [risk 5](../threat-model.md#5-a-root-ca-with-no-limits)
in the threat model, which already plans to re-issue the root with name
constraints. Issuing the new root as P-384 costs nothing extra if it
happens in the same change. A post-quantum root isn't an option yet:
Caddy can't issue ML-DSA certificates, and few clients would verify
them.

[caddy-options]: https://caddyserver.com/docs/caddyfile/options

## Public TLS

Go 1.24 enables X25519MLKEM768 by default when `CurvePreferences` is
unset ([release notes][go1.24]). No Caddyfile here sets curves, and
Caddy 2.11.7 should be built with Go 1.24 or later. So Caddy should
already offer hybrid key exchange to clients that support it. One handshake from a
current browser or `openssl s_client` against a public site would
confirm that Caddy offers it. It wouldn't show how many clients use it.
Seeing that would need Caddy to log the negotiated group, and public
sites carry nothing harvestable enough to justify that.

Leaf certificates use Caddy's default key type. Setting `key_type p384`
is a one-line stopgap if the advisory's signature concern turns out to
be urgent. Under Symbolic's reading it isn't.

[go1.24]: https://go.dev/doc/go1.24#cryptotlspkgcryptotls

## Tailscale

Tailscale v1.106.3 (2 December 2026) says that "WireGuard handshakes
between supported peers include ML-KEM-768" ([changelog][ts-changelog]).
It doesn't define a supported peer. Presumably both ends have to run
1.106.3 or later. That would leave traffic to any older node on
Curve25519 alone, such as double-dealing-character, the travel router,
whose Tailscale binaries are installed by hand. Tailscale's control plane
holds every node key anyway, so the tailnet's exposure is mostly up to
Tailscale.

[ts-changelog]: https://tailscale.com/changelog

## Outcome

The work, in order, is as follows:

1. Move the sops files to post-quantum age recipients. Give each host
   its own age identity, and check that sops-nix decrypts it. Then
   rotate every live secret that was committed before the move.
2. Upgrade any host below OpenSSH 9.0, and every Tailscale node to
   1.106.3 or later.
3. Issue the new Caddy root as P-384 when risk 5's name constraints
   land.
4. Move SSH keys to `ssh-mldsa44-ed25519` once 1Password supports it.

## Open questions

- Which OpenSSH versions do mountain-of-faith and hopeless-masquerade
  run, and which Tailscale version does each node run?
- Does the `sops-nix` revision in `imperishable-night/flake.lock` decrypt
  an `age-keygen -pq` identity?
- Which committed secrets are still valid? That list sets the size of
  the rotation.
