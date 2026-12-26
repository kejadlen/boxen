{
  config,
  lib,
  pkgs,
  ...
}:

let
  subnets = import ./subnets.nix;

  # Each app shares a network only with Caddy, so no other container can
  # reach it and forge the headers that header-trust apps take as a login.
  podmanNetworks = {
    caddy = "--subnet ${subnets.caddy}";
    authelia = "";
    books = "";
    docs = "";
    gotosocial = "--subnet ${subnets.gotosocial}";
    grafana = "--subnet ${subnets.grafana}";
    homebox = "";
    irc = "";
    ketchup = "";
    logs = "";
    # Named so the firewall can open the host's exporters to VictoriaMetrics.
    metrics = "--interface-name podman-metrics";
    quire = "";
    rss = "--subnet ${subnets.rss}";
    traces = "";
    pro-tacts = "";
    # Grafana and the Victorias reach each other here, out of Caddy's reach.
    # Not internal: that resolver ignores outside names, and Go waits 5 s on it.
    # No default route, so VictoriaMetrics' scrapes of the host leave by metrics.
    observability = "--opt no_default_route=true";
  };

  versions = {
    # renovate: packageName=ghcr.io/kejadlen/caddy-kejadlen
    caddy = "2.11.9-2026.11.06";
    gamja = "caf6e99";
  };

  # Bumping the version needs a new hash.
  gamja = pkgs.fetchzip {
    url = "https://github.com/kejadlen/gamja-build/releases/download/gamja-${versions.gamja}/gamja.tar.gz";
    hash = "sha256-Pv12p9VDkWMAz/qfTEjIXQrNglMVXC3jBn3wLpYXSbQ=";
  };

  # Copies, not symlinks, since the container can't follow links into the Nix store.
  setup = pkgs.runCommand "setup" { } ''
    mkdir $out
    cp ${./setup/index.html} $out/index.html
    cp ${../modules/nixos/caddy-root.crt} $out/root.pem
  '';
in
{
  # Containers reach each other by name only on a user-defined network.
  systemd.services = lib.mkMerge [
    (lib.mapAttrs' (
      name: args:
      lib.nameValuePair "podman-network-${name}" {
        path = [ config.virtualisation.podman.package ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
        };
        script = ''
          podman network exists ${name} ||
            podman network create ${args} ${name}
        '';
      }
    ) podmanNetworks)
    (lib.mapAttrs' (
      name: container:
      let
        units = map (network: "podman-network-${network}.service") container.networks;
      in
      lib.nameValuePair "podman-${name}" {
        requires = units;
        after = units;
      }
    ) config.virtualisation.oci-containers.containers)
  ];

  sops.secrets."caddy/ts_authkey" = { };
  sops.secrets."caddy/dnsimple_token" = { };
  sops.secrets."caddy/ca_root_key".restartUnits = [ "podman-caddy.service" ];
  sops.templates."caddy.env" = {
    content = ''
      TS_AUTHKEY=${config.sops.placeholder."caddy/ts_authkey"}
      DNSIMPLE_API_ACCESS_TOKEN=${config.sops.placeholder."caddy/dnsimple_token"}
    '';
    restartUnits = [ "podman-caddy.service" ];
  };

  systemd.tmpfiles.rules = [
    "d /var/lib/caddy/data 0755 root root -"
    "d /var/lib/caddy/config 0755 root root -"
    # alpha's, so rsyncing content in needs no sudo.
    "d /var/lib/gists 0755 alpha users -"
    "d /var/lib/files 0755 alpha users -"
  ];

  virtualisation.oci-containers.containers.caddy = {
    image = "ghcr.io/kejadlen/caddy-kejadlen:${versions.caddy}";
    environmentFiles = [ config.sops.templates."caddy.env".path ];
    ports = [
      "80:80"
      "443:443"
      "443:443/udp"
    ];
    volumes = [
      "${pkgs.replaceVars ./Caddyfile { trusted_proxies = subnets.caddy; }}:/etc/caddy/Caddyfile:ro"
      "${../modules/nixos/caddy-root.crt}:/etc/caddy/pki/root.crt:ro"
      "${config.sops.secrets."caddy/ca_root_key".path}:/etc/caddy/pki/root.key:ro"
      "/var/lib/caddy/data:/data"
      "/var/lib/caddy/config:/config"
      "${gamja}:/srv/gamja:ro"
      "${setup}:/srv/setup:ro"
      "/var/lib/gists:/srv/gists:ro"
      "/var/lib/files:/srv/files:ro"
    ];
    networks = [
      "caddy"
      "authelia"
      "books"
      "docs"
      "gotosocial"
      "grafana"
      "homebox"
      "irc"
      "ketchup"
      "logs"
      "metrics"
      "pro-tacts"
      "quire"
      "rss"
      "traces"
    ];
    # Unbounded, caddy takes the host down with it. Equal memory-swap denies swap.
    extraOptions = [
      "--memory=1g"
      "--memory-swap=1g"
    ];
  };
}
