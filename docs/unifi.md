# UniFi

The home network runs on a UniFi Dream Router (UDR) at 192.168.10.1.
OpenTofu manages its networks, WLANs, and the custom parts of its
zone-based firewall through the [`ubiquiti-community/unifi`][provider]
provider, in [`unifi.tf`](../unifi.tf). Everything else stays in the
UniFi Network UI. The UDR ran Network 11.0.104 when the config was
imported.

[provider]: https://search.opentofu.org/provider/ubiquiti-community/unifi

## What tofu manages

`unifi.tf` holds the following:

- The Home, IoT Local, IoT Cloud, and Guest networks.
- The main, guest, and IoT WLANs. The guest WLAN is on the Home
  network; the Guest network has no WLAN.
- The custom IoT firewall zone, which holds IoT Local and IoT Cloud.
- The custom firewall policies, each with a return-traffic twin created
  automatically:
  - Internal to IoT, allow all.
  - IoT to pi-hole on mountain-of-faith, on TCP and UDP 53.
  - The JetKVM, matched by MAC, to Home Assistant's MQTT broker on TCP
    1883. The JetKVM's firmware publishes its state there.
- Fixed IPs for the clients that other config points at: wled-tree,
  which firmament on mountain-of-faith streams to; mountain-of-faith,
  for IoT DNS; Home Assistant, for the JetKVM's policy; and lolk, for
  the ESPHome add-on's remote builder. Each `unifi_client` adopts the
  existing client.

Zone membership is set on the zone, through `network_ids`, and not on
each network's `firewall_zone_id`. The provider treats the two as
competing owners of the same fact, and setting both makes plans flip
between them.

## IoT DNS

The IoT networks' DHCP hands out pi-hole on mountain-of-faith as the
only DNS server. There's no fallback, because clients spread queries
across every server they're given, and a fallback would let some of
them skip blocking. When pi-hole is down, IoT devices can't resolve
names. pi-hole answers them because its listening mode is `all`, set in
`mountain-of-faith/main.yml`.

## What stays in the UI

The following are left unmanaged:

- The built-in zones (Internal, External, Gateway, Vpn, Hotspot, Dmz).
- The predefined firewall policies. The controller derives them from
  zones and from network settings, such as IoT Local's network isolation
  and its blocked internet access, so the network resources own them.
- The WANs. Only Internet 1 is in use; Internet 2 is the empty slot the
  UDR creates by default.
- The default AP group and user group, which every WLAN references by
  ID.

## Monitoring

unpoller on mountain-of-faith polls the UDR, and VictoriaMetrics scrapes
it every minute. The UniFi dashboard, in
[`imperishable-night/dashboards/unifi.json`](../imperishable-night/dashboards/unifi.json),
sets the UDR's WAN probes beside per-radio and per-client Wi-Fi stats,
to tell a Wi-Fi problem from an internet one. The UDR's own radio stats
start at the bump to unpoller v5.13.6; v5.9.4 reported only the U6
Extender's. The U6
Extender has no Ethernet port, so it meshes to the UDR on its 5 GHz
radio, and that radio carries both backhaul and clients.

Its Roaming row follows the clients that roamed most over the range: a
timeline of which AP each is on, colored by signal, above their roams
over time. That shows a client bouncing between the UDR and the U6
Extender, and the signal it bounced at. With polls a minute apart, a
bounce shorter than that can go unseen; the roam counter still counts
it.

For drilling into one AP or client, the Client Insights and UAP Insights
dashboards are vendored from [unpoller/dashboards][unpoller-dashboards]'
`v2.0.0/` Prometheus exports, as
`imperishable-night/dashboards/unpoller-*.json`. Their exports take the
datasource as an import-time input, which file provisioning doesn't
fill, so each carries a hidden `DS_PROMETHEUS` datasource variable
instead. UAP Insights drops its clock panel, whose plugin isn't
installed. To update one, re-export from upstream and redo both changes.
The other upstream dashboards are left out because they lean on DPI,
which unpoller doesn't collect here, or on stats the UDR doesn't report.

[unpoller-dashboards]: https://github.com/unpoller/dashboards

## Credentials

The provider logs in as `boxen-unifi`, a local-only Limited Admin with
Network rights. Its username and password are a 1Password Login item in
the Arbitrary Definitions vault, read like the other
[provider credentials](secrets.md#opentofu). It uses a password rather
than an API key because the Limited Admin has no option to create one,
and a key created by the owner is likely to carry the owner's rights
over the whole console. The UDR's certificate is self-signed, so the
provider sets `allow_insecure`.

## WLAN names and passphrases

The SSIDs are treated as somewhat sensitive and stay out of the repo.
They and the passphrases come from Hakurei Shrine, a Wireless Router
item in the same vault. Each WLAN has a section, `main`, `guest`, or
`IoT`, with a "network name" and a "wireless network password" field.
The item holds nothing else. The 1Password provider doesn't expose a
Wireless Router item's top-level fields, so only the sections count.

tofu reads the item through a data source rather than an ephemeral
resource, because a WLAN's `name` isn't write-only. That puts the whole
item, passphrases included, in the encrypted state.

Each WLAN sets the passphrase through `passphrase_wo`. Without
`passphrase_wo_version`, the provider sends the passphrase only when it
creates a WLAN. To push a changed passphrase to an existing WLAN, update
it in 1Password, then set or increment that WLAN's
`passphrase_wo_version`.

## Import a resource

Import networks and WLANs by name, as in `id = "name=Home"`. Keep a
WLAN's name out of the repo by building the ID from Hakurei Shrine, as
in `"name=${nonsensitive(local.wifi["main"].ssid)}"`. The provider
recognizes an import ID only in the older 24-character hex format and
treats anything else as a name. Network 11 uses UUIDs, so an import by
ID fails with a "not found" error for a name that looks like the UUID.
Firewall zones and policies import by UUID.

Generate the config with `tofu plan -generate-config-out=<file>`, then
drop `null` attributes and replace literal IDs with references. The
generated config sets `domain_name = ""` on networks without a domain,
which the provider's own validation rejects; leave `domain_name` out
instead.
