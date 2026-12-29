//! Wake-on-LAN (WoL) Magic Packet encoding, MAC list formatting, and multi-subnet
//! UDP broadcast delivery shared by `rc-relay`, desktop nodes, and `rc-mobile`.

use std::{
    net::{Ipv4Addr, SocketAddrV4, UdpSocket},
    time::Duration,
};

use anyhow::{Result, bail};

/// Maximum number of physical NIC MAC addresses tracked per computer.
pub const MAX_MACS: usize = 8;

/// True when `mac` is a valid unicast hardware address (not all-zero, not
/// broadcast, and without the IEEE 802 multicast bit).
pub fn is_valid_unicast_mac(mac: &[u8; 6]) -> bool {
    *mac != [0; 6] && *mac != [0xff; 6] && (mac[0] & 0x01) == 0
}

/// Parses `aa:bb:cc:dd:ee:ff`, `aa-bb-cc-dd-ee-ff`, or `aabbccddeeff` into a
/// validated unicast MAC address.
pub fn parse_mac(s: &str) -> Option<[u8; 6]> {
    let trimmed = s.trim();
    let mut out = [0u8; 6];
    if trimmed.len() == 12 && trimmed.bytes().all(|b| b.is_ascii_hexdigit()) {
        for (i, slot) in out.iter_mut().enumerate() {
            *slot = u8::from_str_radix(&trimmed[2 * i..2 * i + 2], 16).ok()?;
        }
    } else {
        let sep = if trimmed.contains(':') { ':' } else { '-' };
        let mut parts = trimmed.split(sep);
        for slot in &mut out {
            let p = parts.next()?;
            if p.is_empty() || p.len() > 2 {
                return None;
            }
            *slot = u8::from_str_radix(p, 16).ok()?;
        }
        if parts.next().is_some() {
            return None;
        }
    }
    is_valid_unicast_mac(&out).then_some(out)
}

pub fn format_mac(mac: &[u8; 6]) -> String {
    format!(
        "{:02x}:{:02x}:{:02x}:{:02x}:{:02x}:{:02x}",
        mac[0], mac[1], mac[2], mac[3], mac[4], mac[5]
    )
}

/// Filters invalid MACs, removes duplicates preserving order, and caps at [`MAX_MACS`].
pub fn dedup_macs(macs: impl IntoIterator<Item = [u8; 6]>) -> Vec<[u8; 6]> {
    let mut out = Vec::new();
    for m in macs {
        if is_valid_unicast_mac(&m) && !out.contains(&m) {
            out.push(m);
            if out.len() >= MAX_MACS {
                break;
            }
        }
    }
    out
}

pub fn parse_macs_csv(s: &str) -> Vec<[u8; 6]> {
    dedup_macs(s.split(',').filter_map(parse_mac))
}

pub fn format_macs_csv(macs: &[[u8; 6]]) -> String {
    dedup_macs(macs.iter().copied())
        .iter()
        .map(format_mac)
        .collect::<Vec<_>>()
        .join(",")
}

/// Standard 102-byte IEEE 802.3 Wake-on-LAN Magic Packet (`6 × 0xFF` + `16 × MAC`).
pub fn magic_packet(mac: &[u8; 6]) -> [u8; 102] {
    let mut pkt = [0xffu8; 102];
    for i in 0..16 {
        let start = 6 + i * 6;
        pkt[start..start + 6].copy_from_slice(mac);
    }
    pkt
}

/// Exact IPv4 subnet directed broadcast address derived from `(ip, prefix_len)`.
pub fn subnet_broadcast(ip: Ipv4Addr, prefix_len: u8) -> Option<Ipv4Addr> {
    if prefix_len >= 31 || ip.is_unspecified() || ip.is_loopback() || ip.is_link_local() {
        return None;
    }
    let mask = if prefix_len == 0 {
        0
    } else {
        u32::MAX << (32 - prefix_len)
    };
    let bcast = Ipv4Addr::from(u32::from(ip) | !mask);
    (bcast != ip && !bcast.is_unspecified()).then_some(bcast)
}

/// Derives the directed broadcast for `ip` using known local OS NIC `(if_ip, prefix_len)`
/// subnets when `ip` belongs to one (handling `/16`, `/20`, `/22`, `/23`, etc. accurately),
/// falling back to [`directed_broadcast_hint`] only when no local NIC subnet matches.
pub fn directed_broadcast_with_subnets(
    ip: Ipv4Addr,
    subnets: &[(Ipv4Addr, u8)],
) -> Option<Ipv4Addr> {
    for &(if_ip, prefix_len) in subnets {
        if prefix_len == 0 || prefix_len >= 31 {
            continue;
        }
        let mask = u32::MAX << (32 - prefix_len);
        if (u32::from(ip) & mask) == (u32::from(if_ip) & mask) {
            return subnet_broadcast(if_ip, prefix_len);
        }
    }
    directed_broadcast_hint(ip)
}

/// Best-effort `/24` directed broadcast derived from a saved RFC1918 LAN IPv4
/// (useful on mobile sandboxes that cannot enumerate interface netmasks).
pub fn directed_broadcast_hint(ip: Ipv4Addr) -> Option<Ipv4Addr> {
    if !ip.is_private() {
        return None;
    }
    let o = ip.octets();
    (o[3] != 0 && o[3] != 255).then(|| Ipv4Addr::new(o[0], o[1], o[2], 255))
}

/// Active local `(bind_ip, subnet_broadcast)` pairs on the relay server.
#[cfg(feature = "server")]
pub fn server_broadcast_targets() -> Vec<(Ipv4Addr, Ipv4Addr)> {
    let mut out = Vec::new();
    for iface in netdev::get_interfaces() {
        if !iface.is_up() || iface.is_loopback() {
            continue;
        }
        for net in &iface.ipv4 {
            if net.prefix_len() < 31 && !net.addr().is_link_local() && !net.addr().is_loopback() {
                let bcast = subnet_broadcast(net.addr(), net.prefix_len())
                    .unwrap_or_else(|| net.broadcast());
                if bcast.is_unspecified() {
                    continue;
                }
                let pair = (net.addr(), bcast);
                if !out.contains(&pair) {
                    out.push(pair);
                }
            }
        }
    }
    out
}

/// Broadcasts 3 short bursts of WoL Magic Packets across `255.255.255.255`,
/// every `(bind_ip, subnet_broadcast)` interface pair, and any `extra_dests`
/// on UDP ports 9 and 7. Returns the number of UDP packets successfully sent.
pub fn send_magic_packets(
    macs: &[[u8; 6]],
    bound_broadcasts: &[(Ipv4Addr, Ipv4Addr)],
    extra_dests: &[Ipv4Addr],
) -> Result<usize> {
    let clean = dedup_macs(macs.iter().copied());
    if clean.is_empty() {
        bail!("no valid MAC address to wake");
    }
    let packets: Vec<[u8; 102]> = clean.iter().map(magic_packet).collect();
    let ports = [9u16, 7u16];
    let mut sent = 0usize;
    let mut last_err = None;

    let mut global_dests = vec![Ipv4Addr::BROADCAST];
    for &d in extra_dests {
        if !global_dests.contains(&d) {
            global_dests.push(d);
        }
    }
    for &(_, bcast) in bound_broadcasts {
        if !global_dests.contains(&bcast) {
            global_dests.push(bcast);
        }
    }

    for burst in 0..3 {
        if burst > 0 {
            std::thread::sleep(Duration::from_millis(25));
        }

        if let Ok(sock) = UdpSocket::bind(SocketAddrV4::new(Ipv4Addr::UNSPECIFIED, 0)) {
            let _ = sock.set_broadcast(true);
            for pkt in &packets {
                for &dst in &global_dests {
                    for &port in &ports {
                        match sock.send_to(pkt, SocketAddrV4::new(dst, port)) {
                            Ok(_) => sent += 1,
                            Err(e) => last_err = Some(e),
                        }
                    }
                }
            }
        }

        for &(bind_ip, bcast_ip) in bound_broadcasts {
            if let Ok(sock) = UdpSocket::bind(SocketAddrV4::new(bind_ip, 0)) {
                let _ = sock.set_broadcast(true);
                for pkt in &packets {
                    for &dst in &[bcast_ip, Ipv4Addr::BROADCAST] {
                        for &port in &ports {
                            match sock.send_to(pkt, SocketAddrV4::new(dst, port)) {
                                Ok(_) => sent += 1,
                                Err(e) => last_err = Some(e),
                            }
                        }
                    }
                }
            }
        }
    }

    if sent == 0 {
        if let Some(e) = last_err {
            bail!("failed to broadcast WoL packet: {e}");
        }
        bail!("failed to bind UDP socket for WoL broadcast");
    }
    Ok(sent)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn mac_parsing_formatting_and_magic_packet_layout() {
        let m = parse_mac("00:00:5E:00:53:01").unwrap();
        assert_eq!(m, [0x00, 0x00, 0x5e, 0x00, 0x53, 0x01]);
        assert_eq!(format_mac(&m), "00:00:5e:00:53:01");
        assert_eq!(parse_mac("00-00-5e-00-53-01"), Some(m));
        assert_eq!(parse_mac("00005e005301"), Some(m));

        // Reject all-zero, broadcast, and multicast MACs
        assert_eq!(parse_mac("00:00:00:00:00:00"), None);
        assert_eq!(parse_mac("ff:ff:ff:ff:ff:ff"), None);
        assert_eq!(parse_mac("01:00:5e:00:00:fb"), None);

        let pkt = magic_packet(&m);
        assert_eq!(&pkt[..6], &[0xff; 6]);
        for i in 0..16 {
            assert_eq!(&pkt[6 + i * 6..12 + i * 6], &m);
        }

        let csv = format_macs_csv(&[m, m, [0x02, 0x00, 0x00, 0x00, 0x00, 0x02]]);
        assert_eq!(csv, "00:00:5e:00:53:01,02:00:00:00:00:02");
        assert_eq!(parse_macs_csv(&csv).len(), 2);
    }

    #[test]
    fn subnet_broadcast_respects_non_24_netmasks() {
        assert_eq!(
            subnet_broadcast(Ipv4Addr::new(10, 42, 3, 19), 16),
            Some(Ipv4Addr::new(10, 42, 255, 255))
        );
        assert_eq!(
            subnet_broadcast(Ipv4Addr::new(172, 16, 5, 10), 20),
            Some(Ipv4Addr::new(172, 16, 15, 255))
        );
        assert_eq!(subnet_broadcast(Ipv4Addr::new(192, 0, 2, 18), 32), None);

        let subnets = [(Ipv4Addr::new(10, 42, 0, 5), 16u8)];
        assert_eq!(
            directed_broadcast_with_subnets(Ipv4Addr::new(10, 42, 3, 19), &subnets),
            Some(Ipv4Addr::new(10, 42, 255, 255))
        );
        assert_eq!(
            directed_broadcast_with_subnets(Ipv4Addr::new(192, 168, 8, 20), &subnets),
            Some(Ipv4Addr::new(192, 168, 8, 255))
        );
    }
}
