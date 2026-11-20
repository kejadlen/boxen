# Inbound email for services

paperless-ngx and Papra can ingest documents that arrive by email. This
evaluation compares where that mail could land, self-hosted or not. It
covers receiving only. smtp2go keeps relaying outgoing mail, and
Fastmail keeps the personal mailbox. No option is chosen yet.

## Requirements

The following requirements come from [self-hosting](../self-hosting.md)
and from how the two services read mail:

- Mail arrives at addresses on a subdomain, such as `in.kejadlen.dev`,
  so Fastmail's MX records on the apex stay untouched.
- Each service's credential reaches only that service's mail. Fastmail
  rules this out on its own: its app passwords and API tokens are scoped
  to whole data types, like all mail, never to one folder.
- paperless-ngx reads mail over IMAP. Its [mail rules][paperless-mail]
  poll every 10 minutes by default, filter on sender, recipient,
  subject, and body, and move, flag, tag, or delete what they consume.
- Papra has no IMAP support. A relay POSTs each message to Papra's
  `/api/intake-emails/ingest`, and Papra's [intake guides][papra-owl]
  say the instance must be reachable from the internet for its two
  supported relays, OwlRelay and a Cloudflare Email Worker.

[paperless-mail]: https://github.com/paperless-ngx/paperless-ngx/blob/v3.4.2/docs/usage.md#incoming-email
[papra-owl]: https://docs.papra.app/guides/intake-emails-with-owlrelay/

## Papra doesn't need to be public

Papra's Cloudflare relay, [papra-hq/email-proxy][email-proxy], parses
the message with postal-mime and hands it to `@owlrelay/webhook`. That
package POSTs `multipart/form-data` with two kinds of fields:

- `email` holds postal-mime's parsed message as JSON, without its
  attachments.
- `attachments[]` holds one file per attachment.

The `X-Signature` header is a base64 HMAC-SHA256 of the request body,
keyed with `INTAKE_EMAILS_WEBHOOK_SECRET` (`@owlrelay/webhook` 1.x,
`dist/index.mjs`). A small bridge on imperishable-night can rebuild that
request. It would read a Papra-only IMAP mailbox, parse each message,
and POST it to Papra over a podman network. Papra then stays on the
tailnet like every other private app. The bridge works with any option
below that offers IMAP, hosted or not, so the choice comes down to where
the mailboxes live.

[email-proxy]: https://github.com/papra-hq/email-proxy/blob/main/src/index.ts

## Self-hosted options

A self-hosted server would run on imperishable-night and accept SMTP on
port 25. That means adding the port to `linode_inbound` in `main.tf`
and to the NixOS firewall. Linode's [SMTP restriction][linode-smtp]
covers only outbound connections on ports 25, 465, and 587, so
receiving needs no support ticket. Receive-only mail also avoids the
hard part of running mail, which is the sending IP's reputation.

The following table compares the candidates:

| Server | Latest release | In pinned nixpkgs | IMAP | HTTP delivery |
|---|---|---|---|---|
| maddy | 0.9.8, 2026-11-19 | `services.maddy`, 0.9.7 | Yes, labeled beta | None documented |
| Postfix and Dovecot | Not checked | `services.postfix` and `services.dovecot2` | Yes, Dovecot | Postfix `pipe` to a script |
| mox | 0.0.17, 2026-08-19 | Package 0.0.15, no module | Yes, IMAP4rev2 | Webhooks with parsed fields, no attachments |
| Stalwart | 1.1.1, 2026-11-16 | `services.stalwart`, 0.15.5 | Yes, plus JMAP | MTA hooks with parsed headers and body |

[linode-smtp]: https://techdocs.akamai.com/cloud-computing/docs/send-email

### maddy

[maddy][maddy] is one Go binary that receives SMTP and serves IMAP,
with a NixOS module in the pinned nixpkgs. Its homepage still says
"IMAP storage is 'beta'" and points to Dovecot for a stable
implementation. It's maintained, with releases on 2026-10-03,
2026-11-05, and 2026-11-19, the last of which fixed two security
issues. paperless-ngx only searches, fetches, and moves messages in a
mailbox that holds a few messages at a time, which keeps the beta IMAP
exposure small.

[maddy]: https://maddy.email/

### Postfix and Dovecot

The most proven option is Postfix for SMTP and Dovecot for IMAP, both
with NixOS modules. Each service would get a virtual mailbox and its
own Dovecot login. A Postfix `pipe` transport could replace the Papra
bridge. It's two daemons with more configuration than maddy, in
exchange for software that most mail guides assume.

### mox

[mox][mox] is an all-in-one Go server that needs "512MB RAM, any CPU".
Its incoming webhooks carry parsed fields, text and HTML bodies, and
the MIME structure, but "No files" (`webhook/webhook.go`). A Papra
bridge would fetch attachments through its webapi. Its ACME client
supports `tls-alpn-01` and `http-01` but not `dns-01`, and Caddy already
holds ports 80 and 443 on imperishable-night. Its docs call the Docker
image "not recommended", and nixpkgs has the package but no module.
It's at version 0.0.17, with no release since 2026-08-19.

[mox]: https://www.xmox.nl/features/

### Stalwart

[Stalwart][stalwart] is a Rust mail and collaboration server: SMTP,
IMAP, JMAP, POP3, CalDAV, CardDAV, and WebDAV, with a spam filter, a
built-in ACME client, and app passwords whose permissions can be
narrowed. Its MTA hooks POST parsed headers and body at the DATA stage,
which isn't Papra's format, so Papra would still use the bridge.
Stalwart covers far more than receiving mail, which makes it the
largest option here. It also moves fast. 1.0.0, released 2026-10-26,
says "existing v0.16.x deployments cannot be upgraded in place," and
the pinned nixpkgs is still on 0.15.5. The official image,
`ghcr.io/stalwartlabs/stalwart:v1`, would fit the fleet's containers,
but each major upgrade would be a migration, not a version bump.

[stalwart]: https://github.com/stalwartlabs/stalwart/releases/tag/v1.0.0

## Hosted options

A hosted mailbox puts the MX for the subdomain at a provider. The fleet
runs nothing new, but every ingested document passes through the
provider. The following table compares the providers that offer IMAP,
which paperless-ngx needs:

| Provider | Cheapest fitting plan | Limits |
|---|---|---|
| Purelymail | $10 a year | "No hard limits" on users, domains, or storage |
| Migadu | Micro, $19 a year | 5 GB, 200 messages in and 20 out a day, per account |
| Forward Email | Enhanced Protection, $3 a month | 10 GB pooled storage |
| Fastmail | A second user, at least $36 a year more | Duo is $96 a year, against Individual's $60 |

Prices come from each provider's pricing page as of 2026-11-19:
[Purelymail][purelymail], [Migadu][migadu],
[Forward Email][forwardemail], and [Fastmail][fastmail]. Purelymail's
pricing page doesn't mention IMAP or per-mailbox app passwords. Its
IMAP server exists, but the passwords haven't been checked. Forward
Email also offers webhooks on every plan, but its payload format hasn't
been checked.

[purelymail]: https://purelymail.com/pricing
[migadu]: https://migadu.com/pricing/
[forwardemail]: https://forwardemail.net/en/pricing
[fastmail]: https://www.fastmail.com/pricing

Webhook-only services fit Papra but not paperless-ngx, so each would sit
beside an IMAP option instead of replacing it:

- Amazon SES receiving costs $0.10 per 1,000 messages plus $0.09 per
  1,000 256 KB chunks ([pricing][ses]). kejadlen.dev already has SES
  DKIM records for us-west-2.
- Postmark includes inbound on Pro, at $16.50 a month. Its inbound
  webhook sends parsed fields and base64 attachments, with no raw
  message ([pricing][postmark]).
- Mailgun's free plan includes one inbound route ([pricing][mailgun]).
- Cloudflare Email Routing requires the domain's DNS to be on
  Cloudflare ([docs][cloudflare]), and every zone here is on DNSimple.
- smtp2go only sends. Its site describes "a reliable outgoing email
  service" and nothing for receiving.

Each of these would need a public ingest endpoint, or a relay that
rewrites its payload into Papra's.

[ses]: https://aws.amazon.com/ses/pricing/
[postmark]: https://postmarkapp.com/pricing
[mailgun]: https://www.mailgun.com/pricing/
[cloudflare]: https://developers.cloudflare.com/email-service/get-started/route-emails/

## Recommendation

Use IMAP mailboxes for everything, with paperless-ngx reading its own
mailbox and the bridge feeding Papra from another. Of the self-hosted
servers, maddy is the smallest that fits, since it's one binary that
both receives and serves IMAP, and it has a NixOS module. If its beta
IMAP misbehaves with paperless-ngx, Postfix and Dovecot replace it
without changing the design. Stalwart was the earlier pick, but its
size and its migration-only major upgrades cut against
[self-hosting](../self-hosting.md)'s preference for the small option.

Self-hosting keeps the documents in-house at the cost of a public SMTP
listener. Purelymail, at $10 a year, is the hosted fallback. Its trade
is that a third party sees every document. Either way, restrict each
paperless-ngx rule to expected senders with `filter_from`, since anyone
can send to an address on the subdomain. Papra's intake settings have a
sender allowlist, but its docs don't say what it does.
