# The controller's default AP and user groups, which every WLAN uses.
locals {
  unifi_default_ap_group_id   = "3c072427-020b-4574-a8e9-40734cdb4ecc"
  unifi_default_user_group_id = "04620fca-dcab-41a3-a581-851efdeb058a"
}

# Hakurei Shrine: one section per WLAN. A data source rather than an
# ephemeral, since a WLAN's name can't be write-only; the item lands in state.
data "onepassword_item" "wifi" {
  vault = local.op_vault
  title = "Hakurei Shrine"
}

# Without passphrase_wo_version, a passphrase is sent only when a WLAN is
# created; set the version to push a rotation.
locals {
  wifi = {
    for label, section in data.onepassword_item.wifi.section_map : label => {
      ssid       = section.field_map["network name"].value
      passphrase = section.field_map["wireless network password"].value
    }
  }
}

data "unifi_firewall_zone" "internal" {
  name = "Internal"
}

resource "unifi_firewall_zone" "iot" {
  name        = "IoT"
  network_ids = [unifi_network.iot_cloud.id, unifi_network.iot_local.id]
}

resource "unifi_wlan" "guest" {
  ap_group = {
    ids  = [local.unifi_default_ap_group_id]
    mode = "all"
  }
  bss_transition       = true
  dtim_6e              = 3
  dtim_mode            = "default"
  dtim_na              = 3
  dtim_ng              = 1
  enabled              = true
  enhanced_iot         = false
  fast_roaming_enabled = false
  group_rekey          = 0
  hide_ssid            = false
  hotspot2conf_enabled = false
  iapp_enabled         = true
  is_guest             = false
  l2_isolation         = false
  mac_filter = {
    enabled = false
    policy  = "allow"
  }
  minimum_data_rate_2g_kbps      = 1000
  minimum_data_rate_5g_kbps      = 6000
  minrate_setting_preference     = "auto"
  mlo_enabled                    = false
  multicast_enhance              = false
  name                           = local.wifi["guest"].ssid
  nas_identifier_type            = "bssid"
  network_id                     = unifi_network.home.id
  no2ghz_oui                     = true
  passphrase_wo                  = local.wifi["guest"].passphrase
  pmf_mode                       = "optional"
  private_preshared_keys_enabled = false
  proxy_arp                      = false
  radius = {
    mac_auth_enabled = false
  }
  roaming_assistant_6e = {
    enabled = true
    rssi    = -88
  }
  roaming_assistant_na = {
    enabled = false
    rssi    = -75
  }
  security      = "wpapsk"
  uapsd         = false
  user_group_id = local.unifi_default_user_group_id
  vlan_enabled  = false
  wlan_band     = "both"
  wlan_bands    = ["2g", "5g", "6g"]
  wpa = {
    enc  = "ccmp"
    mode = "wpa2"
  }
  wpa3 = {
    enhanced_192 = false
    fast_roaming = false
    support      = true
    transition   = true
  }
}

resource "unifi_network" "guest" {
  auto_scale = true
  dhcp_server = {
    boot = {
      enabled = false
    }
    conflict_checking = true
    dns = {
      enabled = false
    }
    enabled         = true
    gateway_enabled = false
    leasetime       = "24h0m0s"
    ntp = {
      enabled = false
    }
    start               = "192.168.20.6"
    stop                = "192.168.20.254"
    time_offset_enabled = false
    wins = {
      enabled = false
    }
  }
  enabled         = true
  gateway_type    = "default"
  igmp_snooping   = false
  internet_access = true
  ipv6 = {
    aliases                   = []
    client_address_assignment = "slaac"
    interface_type            = "none"
    pd = {
      auto_prefixid_enabled = true
      start                 = "::2"
      stop                  = "::7d1"
    }
    ra = {
      enabled            = true
      preferred_lifetime = "4h0m0s"
      priority           = "high"
    }
    setting_preference = "auto"
  }
  lte_lan             = true
  multicast_dns       = true
  name                = "Guest"
  network_isolation   = false
  purpose             = "guest"
  setting_preference  = "manual"
  subnet              = "192.168.20.1/24"
  third_party_gateway = false
  vlan                = 2
}

resource "unifi_network" "iot_cloud" {
  auto_scale = true
  dhcp_server = {
    boot = {
      enabled = false
    }
    conflict_checking = true
    dns = {
      enabled = true
      servers = [unifi_client.mountain_of_faith.fixed_ip]
    }
    enabled         = true
    gateway_enabled = false
    leasetime       = "24h0m0s"
    ntp = {
      enabled = false
    }
    start               = "192.168.40.6"
    stop                = "192.168.40.254"
    time_offset_enabled = false
    wins = {
      enabled = false
    }
  }
  enabled         = true
  gateway_type    = "default"
  igmp_snooping   = false
  internet_access = true
  ipv6 = {
    aliases        = []
    interface_type = "none"
    pd = {
      auto_prefixid_enabled = false
    }
    ra = {
      enabled = false
    }
    setting_preference = "manual"
  }
  lte_lan             = true
  multicast_dns       = true
  name                = "IoT Cloud"
  network_isolation   = true
  purpose             = "corporate"
  setting_preference  = "manual"
  subnet              = "192.168.40.1/24"
  third_party_gateway = false
  vlan                = 4
}

resource "unifi_network" "home" {
  auto_scale = true
  dhcp_server = {
    boot = {
      enabled = false
    }
    conflict_checking = true
    dns = {
      enabled = false
    }
    enabled         = true
    gateway_enabled = false
    leasetime       = "24h0m0s"
    ntp = {
      enabled = false
    }
    start               = "192.168.10.6"
    stop                = "192.168.10.254"
    time_offset_enabled = false
    wins = {
      enabled = false
    }
  }
  domain_name     = "localdomain"
  enabled         = true
  gateway_type    = "default"
  igmp_snooping   = false
  internet_access = true
  ipv6 = {
    aliases                   = []
    client_address_assignment = "slaac"
    interface_type            = "none"
    pd = {
      auto_prefixid_enabled = false
      start                 = "::2"
      stop                  = "::7d1"
    }
    ra = {
      enabled            = true
      preferred_lifetime = "4h0m0s"
      priority           = "high"
    }
    setting_preference = "auto"
  }
  lte_lan             = true
  multicast_dns       = true
  name                = "Home"
  network_isolation   = false
  purpose             = "corporate"
  setting_preference  = "auto"
  subnet              = "192.168.10.1/24"
  third_party_gateway = false
}

resource "unifi_network" "iot_local" {
  auto_scale = true
  dhcp_server = {
    boot = {
      enabled = false
    }
    conflict_checking = true
    dns = {
      enabled = true
      servers = [unifi_client.mountain_of_faith.fixed_ip]
    }
    enabled         = true
    gateway_enabled = false
    leasetime       = "24h0m0s"
    ntp = {
      enabled = false
    }
    start               = "192.168.30.6"
    stop                = "192.168.30.254"
    time_offset_enabled = false
    wins = {
      enabled = false
    }
  }
  enabled         = true
  gateway_type    = "default"
  igmp_snooping   = false
  internet_access = false
  ipv6 = {
    aliases        = []
    interface_type = "none"
    pd = {
      auto_prefixid_enabled = false
    }
    ra = {
      enabled = false
    }
    setting_preference = "manual"
  }
  lte_lan             = true
  multicast_dns       = true
  name                = "IoT Local"
  network_isolation   = true
  purpose             = "corporate"
  setting_preference  = "manual"
  subnet              = "192.168.30.1/24"
  third_party_gateway = false
  vlan                = 3
}

# firmament on mountain-of-faith streams to this IP.
resource "unifi_client" "wled_tree" {
  mac                    = "c0:cd:d6:3b:b1:e4"
  name                   = "wled-tree"
  fixed_ip               = "192.168.30.46"
  allow_existing         = true
  skip_forget_on_destroy = true
}

# The IoT networks' DHCP hands out pi-hole on this IP as their DNS server.
resource "unifi_client" "mountain_of_faith" {
  mac                    = "e4:5f:01:a3:22:a7"
  name                   = "mountain-of-faith"
  fixed_ip               = "192.168.10.78"
  allow_existing         = true
  skip_forget_on_destroy = true
}

# The JetKVM publishes to Home Assistant's MQTT broker on this IP.
resource "unifi_client" "home_assistant" {
  mac                    = "20:f8:3b:03:81:c7"
  name                   = "home-assistant"
  fixed_ip               = "192.168.10.173"
  allow_existing         = true
  skip_forget_on_destroy = true
}

# Home Assistant's ESPHome add-on pairs with the remote builder on this IP.
resource "unifi_client" "legacy_of_lunatic_kingdom" {
  mac                    = "78:55:36:01:13:c4"
  name                   = "legacy-of-lunatic-kingdom"
  fixed_ip               = "192.168.10.11"
  allow_existing         = true
  skip_forget_on_destroy = true
}

resource "unifi_wlan" "main" {
  ap_group = {
    ids  = [local.unifi_default_ap_group_id]
    mode = "all"
  }
  bss_transition       = true
  dtim_6e              = 3
  dtim_mode            = "default"
  dtim_na              = 3
  dtim_ng              = 1
  enabled              = true
  enhanced_iot         = false
  fast_roaming_enabled = false
  group_rekey          = 0
  hide_ssid            = false
  hotspot2conf_enabled = false
  iapp_enabled         = true
  is_guest             = false
  l2_isolation         = false
  mac_filter = {
    enabled = false
    policy  = "allow"
  }
  minimum_data_rate_2g_kbps      = 1000
  minimum_data_rate_5g_kbps      = 6000
  minrate_setting_preference     = "auto"
  mlo_enabled                    = false
  multicast_enhance              = false
  name                           = local.wifi["main"].ssid
  nas_identifier_type            = "bssid"
  network_id                     = unifi_network.home.id
  no2ghz_oui                     = true
  passphrase_wo                  = local.wifi["main"].passphrase
  pmf_mode                       = "optional"
  private_preshared_keys_enabled = false
  proxy_arp                      = false
  radius = {
    mac_auth_enabled = false
  }
  roaming_assistant_6e = {
    enabled = true
    rssi    = -88
  }
  roaming_assistant_na = {
    enabled = false
    rssi    = -75
  }
  security      = "wpapsk"
  uapsd         = false
  user_group_id = local.unifi_default_user_group_id
  vlan_enabled  = false
  wlan_band     = "both"
  wlan_bands    = ["2g", "5g", "6g"]
  wpa = {
    enc  = "ccmp"
    mode = "wpa2"
  }
  wpa3 = {
    enhanced_192 = false
    fast_roaming = false
    support      = true
    transition   = true
  }
}

resource "unifi_wlan" "iot" {
  ap_group = {
    ids  = [local.unifi_default_ap_group_id]
    mode = "all"
  }
  bss_transition       = true
  dtim_6e              = 3
  dtim_mode            = "default"
  dtim_na              = 3
  dtim_ng              = 1
  enabled              = true
  enhanced_iot         = false
  fast_roaming_enabled = false
  group_rekey          = 0
  hide_ssid            = false
  hotspot2conf_enabled = false
  iapp_enabled         = true
  is_guest             = false
  l2_isolation         = false
  mac_filter = {
    enabled = false
    policy  = "allow"
  }
  minimum_data_rate_2g_kbps      = 1000
  minimum_data_rate_5g_kbps      = 6000
  minrate_setting_preference     = "auto"
  mlo_enabled                    = false
  multicast_enhance              = false
  name                           = local.wifi["IoT"].ssid
  nas_identifier_type            = "bssid"
  network_id                     = unifi_network.iot_local.id
  no2ghz_oui                     = true
  passphrase_wo                  = local.wifi["IoT"].passphrase
  pmf_mode                       = "optional"
  private_preshared_keys_enabled = false
  proxy_arp                      = false
  radius = {
    mac_auth_enabled = false
  }
  roaming_assistant_6e = {
    enabled = true
    rssi    = -88
  }
  roaming_assistant_na = {
    enabled = false
    rssi    = -75
  }
  security      = "wpapsk"
  uapsd         = false
  user_group_id = local.unifi_default_user_group_id
  vlan_enabled  = false
  wlan_band     = "both"
  wlan_bands    = ["2g", "5g", "6g"]
  wpa = {
    enc  = "ccmp"
    mode = "wpa2"
  }
  wpa3 = {
    enhanced_192 = false
    fast_roaming = false
    support      = true
    transition   = true
  }
}

resource "unifi_firewall_policy" "allow_return_traffic" {
  action                = "ALLOW"
  connection_state_type = "ALL"
  connection_states     = []
  create_allow_respond  = true
  description           = ""
  destination = {
    iid                     = ""
    ip_group_id             = ""
    mac                     = ""
    match_mac               = false
    match_opposite_iid      = false
    match_opposite_ips      = false
    match_opposite_networks = false
    match_opposite_ports    = false
    matching_target         = "ANY"
    port_group_id           = ""
    port_matching_type      = "ANY"
    zone_id                 = unifi_firewall_zone.iot.id
  }
  enabled                 = true
  ip_version              = "BOTH"
  logging                 = false
  match_opposite_protocol = false
  name                    = "Allow Return Traffic"
  protocol                = "all"
  schedule = {
    mode           = "ALWAYS"
    normalize      = false
    repeat_on_days = []
    time = {
      range = {
      }
    }
  }
  source = {
    iid                     = ""
    ip_group_id             = ""
    mac                     = ""
    match_mac               = false
    match_opposite_iid      = false
    match_opposite_ips      = false
    match_opposite_networks = false
    match_opposite_ports    = false
    matching_target         = "ANY"
    port_group_id           = ""
    port_matching_type      = "ANY"
    zone_id                 = data.unifi_firewall_zone.internal.id
  }
}

resource "unifi_firewall_policy" "iot_to_pihole" {
  action               = "ALLOW"
  create_allow_respond = true
  name                 = "IoT to pi-hole DNS"
  protocol             = "tcp_udp"
  source = {
    matching_target = "ANY"
    zone_id         = unifi_firewall_zone.iot.id
  }
  destination = {
    ips                = [unifi_client.mountain_of_faith.fixed_ip]
    matching_target    = "IP"
    port               = "53"
    port_matching_type = "SPECIFIC"
    zone_id            = data.unifi_firewall_zone.internal.id
  }
}

resource "unifi_firewall_policy" "jetkvm_to_mqtt" {
  action               = "ALLOW"
  create_allow_respond = true
  name                 = "JetKVM to Home Assistant MQTT"
  protocol             = "tcp"
  source = {
    client_macs     = ["30:52:53:13:52:fe"] # JetKVM Mini W
    matching_target = "CLIENT"
    zone_id         = unifi_firewall_zone.iot.id
  }
  destination = {
    ips                = [unifi_client.home_assistant.fixed_ip]
    matching_target    = "IP"
    port               = "1883"
    port_matching_type = "SPECIFIC"
    zone_id            = data.unifi_firewall_zone.internal.id
  }
}
