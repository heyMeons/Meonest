//! iroh endpoint setup shared by the lobby's core, the host and the viewer.

use std::{
    net::{IpAddr, SocketAddr},
    path::{Path, PathBuf},
    sync::Arc,
    time::Duration,
};

use anyhow::{Context, Result, anyhow};
use iroh::{
    Endpoint, EndpointAddr, EndpointId, RelayConfig, RelayMap, RelayMode, RelayUrl, SecretKey, TransportAddr,
    endpoint::{Connection, QuicTransportConfig, presets},
};

#[cfg(any(test, feature = "desktop"))]
use iroh::endpoint::PathStats;
use crate::log;
#[cfg(any(test, feature = "desktop"))]
use crate::proto::ALPN;

// The public relays, the transport settings and the path checks Android uses too.
pub use rc_net::net::*;

pub use rc_proto::proto::{
    CLOSE_BUSY, CLOSE_DENIED, CLOSE_DISCONNECTED, CLOSE_HANDOFF, CLOSE_LOCKED, CLOSE_NO_ANSWER, CLOSE_NO_DIRECT,
    CLOSE_NOT_MET, CLOSE_SHUTDOWN, CLOSE_STOPPED,
};

/// Why the host closed the connection, in words.
pub fn close_text(code: u32) -> &'static str {
    use crate::i18n::tr;
    match code {
        CLOSE_NOT_MET => tr("对方不认识本机，先贴对方的连接码", "Not paired yet — enter their connection code first"),
        crate::proto::CLOSE_DISPLAY_UNAVAILABLE => tr("目标显示器不可用", "Target display unavailable"),
        crate::proto::CLOSE_CAPTURE_FAILED => tr("对方无法采集画面", "Remote capture failed"),
        CLOSE_BUSY => tr("对方正被别的设备控制", "Remote PC is being controlled by another device"),
        CLOSE_SHUTDOWN => tr("对方在重启或关机", "Remote PC is restarting or shutting down"),
        CLOSE_STOPPED => tr("对方关闭了软件", "Remote PC closed the app"),
        CLOSE_DENIED => tr("对方拒绝了", "Connection was denied"),
        CLOSE_NO_ANSWER => tr("对方没有确认", "No response on remote PC"),
        CLOSE_LOCKED => tr("对方锁屏了", "Remote PC is locked"),
        CLOSE_NO_DIRECT => tr("找不到直连", "Could not establish direct connection"),
        CLOSE_DISCONNECTED => tr("对方点了断开", "Disconnected by remote PC"),
        CLOSE_HANDOFF => tr("对方正在切换后台服务", "Remote PC is switching to background service"),
        _ => tr("对方结束了会话", "Session ended by remote PC"),
    }
}

pub fn node_protocols() -> Vec<Vec<u8>> {
    vec![
        #[cfg(feature = "desktop")]
        ALPN.to_vec(),
        crate::meet::ALPN.to_vec(),
        crate::term::ALPN.to_vec(),
        rc_proto::files::FILES_ALPN.to_vec(),
    ]
}

/// Which relays an endpoint keeps a connection to (its home is the fastest).
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Relays {
    /// This computer's own relays; when non-empty, home instead of the public ones.
    pub own: Vec<RelayUrl>,
    /// Without an own relay: the public relays (else none at all).
    pub public: bool,
    /// The other side's self-hosted relays (a session window's peer). They
    /// let through only devices on their roster, so the session key must
    /// show its device proof there too.
    pub theirs: Vec<RelayUrl>,
    /// Sent to every self-hosted relay: a device proof, for a session key (see `ident`).
    pub token: Option<String>,
    /// Stay connected to every own relay (the node), not only to the home
    /// one: other devices reach this computer through any of them.
    pub keep: bool,
}

impl Relays {
    pub fn map(&self) -> Option<RelayMap> {
        rc_relay::tls::learn_all(self.own.iter().chain(&self.theirs));
        let config = |u: &RelayUrl| {
            let c = RelayConfig::from(u.clone());
            match &self.token {
                Some(t) => c.with_auth_token(t.clone()),
                None => c,
            }
        };
        let mut v: Vec<RelayConfig> = Vec::new();
        if !self.own.is_empty() {
            v.extend(self.own.iter().map(|u| if self.keep { config(u).keep_connected() } else { config(u) }));
            if let Some(assist) = ipv4_assist_relay(self) {
                if !self.own.contains(&assist) {
                    v.push(RelayConfig::from(assist).keep_connected());
                }
            }
        } else if self.public {
            v.extend(public_relays().into_iter().map(RelayConfig::from));
        }
        for u in &self.theirs {
            if public_index(u).is_none() && !self.own.contains(u) {
                v.push(config(u));
            }
        }
        (!v.is_empty()).then(|| RelayMap::from_iter(v))
    }
}

/// True when `url` is statically known to resolve only to IPv6 (a bracketed
/// IPv6 literal or an IPv6-encoded `sslip.io` / `nip.io` wildcard hostname).
pub fn ipv6_only_host(url: &RelayUrl) -> bool {
    let Some(raw) = url.host_str() else {
        return false;
    };
    if let Some(v6) = raw.strip_prefix('[').and_then(|s| s.strip_suffix(']')) {
        return v6.parse::<std::net::Ipv6Addr>().is_ok();
    }
    let host = raw.trim_end_matches('.').to_ascii_lowercase();
    let prefix = host
        .strip_suffix(".sslip.io")
        .or_else(|| host.strip_suffix(".nip.io"));
    let Some(label) = prefix.and_then(|p| p.rsplit('.').next()) else {
        return false;
    };
    label.contains('-') && label.replace('-', ":").parse::<std::net::Ipv6Addr>().is_ok()
}

/// Dual-stack public signaling bridge (`aps1`) kept alongside pure-IPv6
/// self-hosted relays so controllers and wearables on IPv4-only networks
/// (such as Wear OS Bluetooth companion proxy or IPv4-only outdoor Wi-Fi)
/// can still reach this node over E2EE QUIC when the self-hosted relay has
/// no IPv4 address. Desktop screen video still refuses public relays.
pub fn ipv4_assist_relay(r: &Relays) -> Option<RelayUrl> {
    if r.keep && !r.own.is_empty() && r.own.iter().all(ipv6_only_host) {
        public_relay(3)
    } else {
        None
    }
}

/// Returns the `aps1` dual-stack assist relay when every configured own relay
/// URL is statically IPv6-only.
pub fn own_groups_need_ipv4_assist(
    own_groups: &[Vec<RelayUrl>],
    _public_relays_enabled: bool,
) -> Option<RelayUrl> {
    if !own_groups.is_empty() && own_groups.iter().flatten().all(ipv6_only_host) {
        public_relay(3)
    } else {
        None
    }
}

fn bare_ip_of_host(raw: &str) -> Option<IpAddr> {
    if let Some(v6) = raw.strip_prefix('[').and_then(|s| s.strip_suffix(']')) {
        return v6.parse::<std::net::Ipv6Addr>().ok().map(IpAddr::V6);
    }
    raw.parse::<IpAddr>().ok()
}

/// Extracts `(canonical_ip, port)` from a bare IP literal or `*.sslip.io` / `*.nip.io` relay URL.
pub fn canonical_relay_ip_port(url: &RelayUrl) -> Option<(IpAddr, u16)> {
    let port = url.port_or_known_default().unwrap_or(443);
    let d = url.host_str()?;
    if let Some(ip) = bare_ip_of_host(d) {
        return Some((ip, port));
    }
    let clean = d.trim_end_matches('.').to_ascii_lowercase();
    let prefix = clean
        .strip_suffix(".sslip.io")
        .or_else(|| clean.strip_suffix(".nip.io"))?;
    let parts: Vec<&str> = prefix.rsplit('.').take(4).collect();
    if parts.len() == 4 {
        let dotted = format!("{}.{}.{}.{}", parts[3], parts[2], parts[1], parts[0]);
        if let Ok(v4) = dotted.parse::<std::net::Ipv4Addr>() {
            return Some((IpAddr::V4(v4), port));
        }
    }
    let label = prefix.rsplit('.').next()?;
    if label.contains('-') {
        if let Ok(v4) = label.replace('-', ".").parse::<std::net::Ipv4Addr>() {
            return Some((IpAddr::V4(v4), port));
        }
        if let Ok(v6) = label.replace('-', ":").parse::<std::net::Ipv6Addr>() {
            return Some((IpAddr::V6(v6), port));
        }
    }
    None
}

/// Deduplicates `urls` and prunes redundant bare-IPv6 literal relay URLs when a pinned
/// `sslip.io`/`nip.io` domain (or pinned URL) for the exact same `(IpAddr, port)` is present.
/// Returns `true` if `urls` was modified.
pub fn prune_redundant_relay_urls(urls: &mut Vec<RelayUrl>) -> bool {
    let before = urls.len();
    let mut deduped: Vec<RelayUrl> = Vec::with_capacity(urls.len());
    for u in urls.drain(..) {
        if !deduped.contains(&u) {
            deduped.push(u);
        }
    }
    let snapshot = deduped.clone();
    deduped.retain(|u| {
        let is_bare_ip = u.host_str().and_then(bare_ip_of_host).is_some();
        if !is_bare_ip {
            return true;
        }
        let Some(target) = canonical_relay_ip_port(u) else {
            return true;
        };
        let u_pinned = rc_relay::tls::pin_of(u).is_some();
        let has_better_alias = snapshot.iter().any(|other| {
            if other == u || canonical_relay_ip_port(other) != Some(target) {
                return false;
            }
            let other_domain = other.host_str().is_some_and(|h| bare_ip_of_host(h).is_none());
            let other_pinned = rc_relay::tls::pin_of(other).is_some();
            (other_domain && (other_pinned || !u_pinned)) || (other_pinned && !u_pinned)
        });
        !has_better_alias
    });
    let changed = deduped.len() != before;
    *urls = deduped;
    changed
}

/// Active physical unicast MAC addresses on this computer suitable for Wake-on-LAN
/// (wired Ethernet with default gateway first, then active Wi-Fi/LAN NICs; skips
/// loopback, VM switches, VPN tunnels, and Apple AWDL/Low-Latency interfaces).
pub fn local_wake_macs() -> Vec<[u8; 6]> {
    let mut ranked: Vec<(u8, [u8; 6])> = Vec::new();
    for i in netdev::get_interfaces() {
        if !i.is_up() || i.is_loopback() {
            continue;
        }
        let Some(mac_addr) = i.mac_addr else { continue };
        let mac = mac_addr.octets();
        if !rc_relay::wol::is_valid_unicast_mac(&mac) {
            continue;
        }
        let name_low = i.name.to_ascii_lowercase();
        if ["utun", "tun", "tap", "awdl", "llw", "anpi", "bridge", "gif", "stf", "lo"]
            .iter()
            .any(|p| name_low.starts_with(p))
        {
            continue;
        }
        let label = format!(
            "{} {} {}",
            i.name,
            i.friendly_name.as_deref().unwrap_or(""),
            i.description.as_deref().unwrap_or("")
        )
        .to_ascii_lowercase();
        if ["vethernet", "wsl", "hyper-v", "vmware", "virtualbox", "docker"]
            .iter()
            .any(|k| label.contains(k))
        {
            continue;
        }
        let has_lan_v4 = i
            .ipv4
            .iter()
            .any(|n| !n.addr().is_loopback() && !n.addr().is_link_local());
        let has_global_v6 = i
            .ipv6
            .iter()
            .any(|n| (n.addr().segments()[0] & 0xe000) == 0x2000);
        if !has_lan_v4 && !has_global_v6 {
            continue;
        }
        let rank = if i.gateway.is_some() { 0 } else { 1 };
        ranked.push((rank, mac));
    }
    ranked.sort_by_key(|&(rank, _)| rank);
    rc_relay::wol::dedup_macs(ranked.into_iter().map(|(_, m)| m))
}

/// Non-blocking cached physical NIC MAC snapshot (15 s TTL, refreshed on `spawn_blocking`)
/// so async Tokio workers handling `guests_loop` or `ADMIN_GET_MACS` never block on OS NIC queries.
pub async fn local_wake_macs_async() -> Vec<[u8; 6]> {
    use std::sync::Mutex;
    use std::time::Instant;

    static CACHE: Mutex<Option<(Instant, Vec<[u8; 6]>)>> = Mutex::new(None);
    const TTL: Duration = Duration::from_secs(15);

    if let Some((at, macs)) = CACHE.lock().unwrap().as_ref()
        && at.elapsed() < TTL
    {
        return macs.clone();
    }
    let macs = tokio::task::spawn_blocking(local_wake_macs)
        .await
        .unwrap_or_default();
    *CACHE.lock().unwrap() = Some((Instant::now(), macs.clone()));
    macs
}

/// Active local `(bind_ip, subnet_broadcast)` pairs for direct LAN WoL delivery.
pub fn local_broadcast_targets() -> Vec<(std::net::Ipv4Addr, std::net::Ipv4Addr)> {
    let mut out = Vec::new();
    for i in netdev::get_interfaces() {
        if !i.is_up() || i.is_loopback() {
            continue;
        }
        for n in &i.ipv4 {
            if n.prefix_len() < 31 && !n.addr().is_loopback() && !n.addr().is_link_local() {
                let bcast = rc_relay::wol::subnet_broadcast(n.addr(), n.prefix_len())
                    .unwrap_or_else(|| n.broadcast());
                if bcast.is_unspecified() {
                    continue;
                }
                let pair = (n.addr(), bcast);
                if !out.contains(&pair) {
                    out.push(pair);
                }
            }
        }
    }
    out
}

/// Active local `(if_ip, prefix_len)` IPv4 subnets for accurate directed-broadcast derivation.
pub fn local_ipv4_subnets() -> Vec<(std::net::Ipv4Addr, u8)> {
    let mut out = Vec::new();
    for i in netdev::get_interfaces() {
        if !i.is_up() || i.is_loopback() {
            continue;
        }
        for n in &i.ipv4 {
            if n.prefix_len() < 31 && !n.addr().is_loopback() && !n.addr().is_link_local() {
                let pair = (n.addr(), n.prefix_len());
                if !out.contains(&pair) {
                    out.push(pair);
                }
            }
        }
    }
    out
}

/// Whether `url` is one of the public relays (for the path selector).
fn is_public(url: &RelayUrl) -> bool {
    public_index(url).is_some()
}

/// The primary relay (its addresses) for the path choice; empty for none
/// (`rc_net::select`). Set from the settings by the node and the viewer.
pub fn set_primary(relay: Vec<RelayUrl>) {
    rc_net::select::set_primary(relay);
}

/// An endpoint for dialing one session or terminal (the viewer, `exec`).
pub async fn endpoint(secret: SecretKey, relays: &Relays, ip: bool) -> Result<Endpoint> {
    let mut b = builder(secret, transport_config());
    if !ip {
        b = b.clear_ip_transports();
    }
    bind(b, relays).await
}

/// Stable listener for paired LAN/VPN peers. UDP 47821 is reserved for discovery.
const NODE_UDP_PORT: u16 = 47820;

/// The node's long-lived endpoint: lobby links, and the host side of sessions.
pub async fn node_endpoint(secret: SecretKey, relays: &Relays) -> Result<Endpoint> {
    let b = builder(secret, meet_transport_config());
    bind(b.prefer_udp_port(NODE_UDP_PORT), relays).await
}

async fn bind(b: iroh::endpoint::Builder, relays: &Relays) -> Result<Endpoint> {
    // No relay of its own: an empty map, not RelayMode::Disabled, which
    // would also refuse the other side's relay named in a connection code.
    let map = relays.map().unwrap_or_else(iroh::RelayMap::empty);
    b.relay_mode(RelayMode::Custom(map)).bind().await.map_err(|e| anyhow!("bind: {e:#}"))
}

#[cfg(all(test, windows))]
pub(crate) const POOLED_CLI_TEST_CHILD: &str = "RC_TEST_ISOLATED_POOLED_CLI";

fn builder(secret: SecretKey, transport: QuicTransportConfig) -> iroh::endpoint::Builder {
    let b = Endpoint::builder(presets::Minimal)
        .secret_key(secret)
        .alpns(node_protocols())
        .transport_config(transport)
        .ca_tls_config(rc_relay::tls::ca())
        .path_selector(Arc::new(rc_net::select::Prefer::new(is_public)));
    #[cfg(all(test, windows))]
    if std::env::var_os(POOLED_CLI_TEST_CHILD).as_deref() == Some(std::ffi::OsStr::new("1")) {
        return b.clear_ip_transports().bind_addr("127.0.0.1:0").expect("loopback test bind address");
    }
    match ipv6_detour() {
        Some(src) => {
            log!("IPv6 to the internet leaves from {src}, not a public address of this computer (a gateway in between, such as a proxy router): no IPv6 for direct connections");
            b.clear_ip_transports().bind_addr("0.0.0.0:0").expect("valid bind address")
        }
        None => b,
    }
}

/// The relay this endpoint is reachable through now, if any.
pub fn home_relay(ep: &Endpoint) -> Option<RelayUrl> {
    ep.addr().relay_urls().next().cloned()
}

/// `%APPDATA%\remote-control\device.key` unless overridden.
#[cfg(windows)]
pub fn default_key_path() -> PathBuf {
    let base = std::env::var_os("APPDATA").map(PathBuf::from).unwrap_or_else(|| PathBuf::from("."));
    base.join("remote-control").join("device.key")
}

/// The platform's per-user data directory unless overridden.
#[cfg(unix)]
pub fn default_key_path() -> PathBuf {
    crate::service::user_data_dir().join("device.key")
}

/// Held by the one process whose endpoint is online with a device key. The
/// relay keeps one connection per device id: when a second endpoint with the
/// id connects, it tells the first "Another endpoint connected with the same
/// endpoint id" and sends it nothing more. Session windows use keys of their
/// own (see `ident`), so only a second lobby or host would clash. An
/// exclusively opened file next to the key; Windows lets go of it when the
/// process ends, however it ends.
pub struct IdLock(#[allow(dead_code)] std::fs::File);

impl IdLock {
    /// Waits up to `wait` for another process to let go.
    #[cfg(windows)]
    pub fn acquire(key: &Path, wait: Duration) -> Result<IdLock> {
        use std::os::windows::fs::OpenOptionsExt;
        const ERROR_SHARING_VIOLATION: i32 = 32;
        let mut name = key.file_name().unwrap_or_default().to_os_string();
        name.push(".online");
        let path = key.with_file_name(name);
        let until = std::time::Instant::now() + wait;
        loop {
            match std::fs::OpenOptions::new().write(true).create(true).truncate(true).share_mode(0).open(&path) {
                Ok(f) => return Ok(IdLock(f)),
                Err(e) if e.raw_os_error() == Some(ERROR_SHARING_VIOLATION) => {
                    if std::time::Instant::now() >= until {
                        return Err(anyhow!(
                            "another remote-control process is online with this device key ({})",
                            key.display()
                        ));
                    }
                    std::thread::sleep(Duration::from_millis(50));
                }
                Err(e) => return Err(anyhow!("{}: {e}", path.display())),
            }
        }
    }

    /// Unix: an exclusive `flock` on the file, which the system
    /// lets go of when the process ends, however it ends.
    #[cfg(unix)]
    pub fn acquire(key: &Path, wait: Duration) -> Result<IdLock> {
        use std::os::fd::AsRawFd;
        let mut name = key.file_name().unwrap_or_default().to_os_string();
        name.push(".online");
        let path = key.with_file_name(name);
        if let Some(dir) = path.parent() {
            let _ = std::fs::create_dir_all(dir);
        }
        let f = std::fs::OpenOptions::new()
            .write(true)
            .create(true)
            .truncate(false)
            .open(&path)
            .map_err(|e| anyhow!("{}: {e}", path.display()))?;
        let until = std::time::Instant::now() + wait;
        loop {
            if unsafe { libc::flock(f.as_raw_fd(), libc::LOCK_EX | libc::LOCK_NB) } == 0 {
                return Ok(IdLock(f));
            }
            if std::time::Instant::now() >= until {
                return Err(anyhow!(
                    "another remote-control process is online with this device key ({})",
                    key.display()
                ));
            }
            std::thread::sleep(Duration::from_millis(50));
        }
    }
}

/// The device identity. Created on first use and kept, so the id stays the same.
pub fn load_key(p: &Path) -> Result<SecretKey> {
    if let Ok(b) = std::fs::read(p) {
        let arr: [u8; 32] = b.as_slice().try_into().context("key file must be 32 bytes")?;
        return Ok(SecretKey::from_bytes(&arr));
    }
    let k = SecretKey::generate();
    if let Some(dir) = p.parent() {
        std::fs::create_dir_all(dir).with_context(|| format!("create {}", dir.display()))?;
    }
    std::fs::write(p, k.to_bytes()).with_context(|| format!("write {}", p.display()))?;
    Ok(k)
}

pub fn path_label(kind: PathKind) -> &'static str {
    match kind {
        PathKind::None => crate::i18n::tr("无通路", "No path"),
        PathKind::Direct => crate::i18n::tr("直连", "Direct"),
        PathKind::Relay => crate::i18n::tr("中转", "Private Relay"),
        PathKind::Public => crate::i18n::tr("公共节点", "Public Relay"),
    }
}

/// Kind, address and round trip in ms of the path used for sending.
/// Falls back to the live path (`cwnd > 0`) carrying the most bytes if `noq`
/// temporarily cleared `is_selected()` while traffic is still flowing, matching
/// [`path_congestion`] so RTT reporting and bandwidth probing never go blind.
pub fn selected_path(conn: &Connection) -> (PathKind, String, f64) {
    let format_addr = |addr: &TransportAddr, rtt: f64| match addr {
        TransportAddr::Relay(u) if public_index(u).is_some() => (PathKind::Public, u.to_string(), rtt),
        TransportAddr::Relay(u) => (PathKind::Relay, u.to_string(), rtt),
        TransportAddr::Ip(sa) => (PathKind::Direct, describe_ip(sa), rtt),
        other => (PathKind::Direct, format!("{other:?}"), rtt),
    };
    let paths = conn.paths();
    let mut fallback: Option<((PathKind, String, f64), u64)> = None;
    for p in paths.iter() {
        let st = p.stats();
        if p.is_selected() && st.cwnd > 0 {
            return format_addr(p.remote_addr(), p.rtt().as_secs_f64() * 1000.0);
        }
        if st.cwnd > 0 && fallback.as_ref().is_none_or(|(_, bytes)| st.sent_bytes >= *bytes) {
            fallback = Some((format_addr(p.remote_addr(), p.rtt().as_secs_f64() * 1000.0), st.sent_bytes));
        }
    }
    if let Some((res, _)) = fallback {
        return res;
    }
    for p in paths.iter() {
        if p.is_selected() {
            return format_addr(p.remote_addr(), p.rtt().as_secs_f64() * 1000.0);
        }
    }
    (PathKind::None, String::new(), 0.0)
}

pub use rc_net::net::selected_path as selected_path_kind_rtt;

/// A LAN address the connection reaches the other side on: the selected path
/// if it is one, else any other live direct path to a LAN address. A device
/// on the LAN stays "on the LAN" while the selector briefly prefers another
/// path (a relay at the start, or a public relay path opened alongside).
pub fn lan_addr(conn: &Connection) -> Option<SocketAddr> {
    let paths = conn.paths();
    let lan = |a: &TransportAddr| match a {
        TransportAddr::Ip(sa) if is_lan(sa.ip()) || on_own_link(sa.ip()) => Some(*sa),
        _ => None,
    };
    paths
        .iter()
        .filter(|p| p.is_selected())
        .find_map(|p| lan(p.remote_addr()))
        .or_else(|| paths.iter().filter(|p| p.stats().cwnd > 0).find_map(|p| lan(p.remote_addr())))
}

/// The connection's paths for a log line: address, `*` for the selected one,
/// and the congestion window (0 once closed).
pub fn describe_paths(conn: &Connection) -> String {
    let paths = conn.paths();
    let v: Vec<String> = paths
        .iter()
        .map(|p| {
            let a = match p.remote_addr() {
                TransportAddr::Ip(sa) => sa.to_string(),
                TransportAddr::Relay(u) => format!("relay {u}"),
                other => format!("{other:?}"),
            };
            format!("{}{a} cwnd {}", if p.is_selected() { "*" } else { "" }, p.stats().cwnd)
        })
        .collect();
    if v.is_empty() { "no paths".into() } else { v.join(", ") }
}

/// Waits up to `limit` for the connection to have a LAN path (`lan_addr`):
/// a device dialing over its relay and the LAN at once may finish the
/// handshake on the relay, and the LAN path opens a moment later.
pub async fn wait_lan_addr(conn: &Connection, limit: Duration) -> Option<SocketAddr> {
    let until = tokio::time::Instant::now() + limit;
    loop {
        if let Some(a) = lan_addr(conn) {
            return Some(a);
        }
        if tokio::time::Instant::now() >= until || conn.close_reason().is_some() {
            return None;
        }
        tokio::time::sleep(Duration::from_millis(50)).await;
    }
}

#[cfg(feature = "desktop")]
/// Congestion state of the path carrying the data: (window bytes, bandwidth
/// estimate bits/s, packets lost so far, congestion events so far). The
/// selected path, unless noq already dropped it (all zero): then the live path
/// that sent the most.
pub fn path_congestion(conn: &Connection) -> Option<(u64, Option<u64>, u64, u64)> {
    let paths = conn.paths();
    select_path_congestion(paths.iter().map(|p| (p.is_selected(), p.stats())))
}

#[cfg(any(test, feature = "desktop"))]
fn select_path_congestion(paths: impl IntoIterator<Item = (bool, PathStats)>) -> Option<(u64, Option<u64>, u64, u64)> {
    let mut best: Option<PathStats> = None;
    for (is_selected, s) in paths {
        if s.cwnd == 0 {
            continue;
        }
        if is_selected {
            return Some((s.cwnd, s.bandwidth_estimate, s.lost_packets, s.congestion_events));
        }
        if best.as_ref().is_none_or(|b| s.sent_bytes >= b.sent_bytes) {
            best = Some(s);
        }
    }
    let s = best?;
    Some((s.cwnd, s.bandwidth_estimate, s.lost_packets, s.congestion_events))
}

#[cfg(feature = "desktop")]
/// Single-snapshot path stats for video pacing: `(bandwidth_estimate_bps, selected_kind, selected_rtt_ms)`.
///
/// Reads `conn.paths()` once and `p.stats()` at most once per path, returning
/// immediately when the selected path is live (`cwnd > 0`). Otherwise preserves
/// the fallback bandwidth from the live path with the most sent bytes alongside
/// the selected path's kind and RTT (or `(PathKind::None, 0.0)` if none is selected).
pub fn pacing_path(conn: &Connection) -> (Option<u64>, PathKind, f64) {
    let paths = conn.paths();
    select_pacing_path(paths.iter(), |p| p.is_selected(), |p| path_kind(p.remote_addr()), |p| p.stats())
}

#[cfg(any(test, feature = "desktop"))]
fn select_pacing_path<P>(
    paths: impl IntoIterator<Item = P>,
    mut is_selected: impl FnMut(&P) -> bool,
    mut kind_of: impl FnMut(&P) -> PathKind,
    mut stats_of: impl FnMut(&P) -> PathStats,
) -> (Option<u64>, PathKind, f64) {
    let mut selected: Option<(PathKind, f64)> = None;
    let mut fallback: Option<(u64, Option<u64>)> = None;
    for p in paths {
        let s = stats_of(&p);
        if is_selected(&p) {
            if s.cwnd > 0 {
                let (kind, rtt) = selected.unwrap_or_else(|| (kind_of(&p), s.rtt.as_secs_f64() * 1000.0));
                return (s.bandwidth_estimate, kind, rtt);
            }
            if selected.is_none() {
                selected = Some((kind_of(&p), s.rtt.as_secs_f64() * 1000.0));
            }
            continue;
        }
        if s.cwnd > 0 && fallback.is_none_or(|(best_sent, _)| s.sent_bytes >= best_sent) {
            fallback = Some((s.sent_bytes, s.bandwidth_estimate));
        }
    }
    let (kind, rtt) = selected.unwrap_or((PathKind::None, 0.0));
    (fallback.and_then(|(_, bw)| bw), kind, rtt)
}

/// Whether a global IPv6 address is on one of this computer's own on-link
/// prefixes: a device on the same home network reached over IPv6 (often the
/// path QUIC picks there) is on the LAN, though its address is public. The
/// interface list is read at most every 5 s.
pub fn on_own_link(ip: IpAddr) -> bool {
    let IpAddr::V6(v6) = ip else { return false };
    if (v6.segments()[0] & 0xe000) != 0x2000 {
        return false;
    }
    static NETS: std::sync::Mutex<Option<(std::time::Instant, Vec<(std::net::Ipv6Addr, u8)>)>> = std::sync::Mutex::new(None);
    let mut nets = NETS.lock().unwrap();
    if nets.as_ref().is_none_or(|(t, _)| t.elapsed() > Duration::from_secs(5)) {
        #[cfg(windows)]
        let interfaces = netdev_snapshot::address_snapshot();
        #[cfg(unix)]
        let interfaces = netdev::get_interfaces();
        let list = interfaces.into_iter()
            .filter(|i| i.is_up() && !i.is_loopback())
            .flat_map(|i| i.ipv6.into_iter().map(|n| (n.addr(), n.prefix_len())))
            .filter(|(a, len)| (a.segments()[0] & 0xe000) == 0x2000 && (48..=64).contains(len))
            .collect();
        *nets = Some((std::time::Instant::now(), list));
    }
    nets.as_ref().is_some_and(|(_, list)| list.iter().any(|(a, len)| same_prefix(*a, v6, *len)))
}

fn same_prefix(a: std::net::Ipv6Addr, b: std::net::Ipv6Addr, len: u8) -> bool {
    let mask = u128::MAX.checked_shl(128 - u32::from(len)).unwrap_or(0);
    u128::from(a) & mask == u128::from(b) & mask
}

pub fn is_lan(ip: IpAddr) -> bool {
    match ip {
        IpAddr::V4(v4) => v4.is_private() || v4.is_link_local(),
        IpAddr::V6(v6) => v6.is_unicast_link_local() || v6.is_unique_local(),
    }
}

fn describe_ip(sa: &SocketAddr) -> String {
    format!("{}{sa}", if is_lan(sa.ip()) { crate::i18n::tr("局域网 ", "LAN ") } else { "" })
}

pub fn dial_addr(id: EndpointId, ips: &[SocketAddr], relays: &[RelayUrl]) -> EndpointAddr {
    rc_relay::tls::learn_all(relays);
    let mut t: Vec<TransportAddr> = ips.iter().copied().map(TransportAddr::Ip).collect();
    t.extend(relays.iter().cloned().map(TransportAddr::Relay));
    EndpointAddr::from_parts(id, t)
}


#[cfg(test)]
mod tests {
    use super::*;

    /// A collision affects only its address family. Closing the old endpoint must
    /// release the socket even while another part of the app still holds a clone.
    #[tokio::test]
    async fn preferred_udp_port_conflict_and_renewal() {
        use std::net::{Ipv4Addr, Ipv6Addr, UdpSocket};

        let occupied = UdpSocket::bind((Ipv4Addr::LOCALHOST, 0)).unwrap();
        let port = occupied.local_addr().unwrap().port();
        let mut b = Endpoint::builder(presets::Minimal)
            .clear_ip_transports().bind_addr((Ipv4Addr::LOCALHOST, 0)).unwrap();
        let v6 = UdpSocket::bind((Ipv6Addr::LOCALHOST, port)).is_ok();
        if v6 {
            b = b.bind_addr((Ipv6Addr::LOCALHOST, 0)).unwrap();
        }
        let ep = b.prefer_udp_port(port).bind().await.unwrap();
        let sockets = ep.bound_sockets();
        let fallback = sockets.iter().find(|a| a.is_ipv4()).unwrap();
        assert_ne!(fallback.port(), 0);
        assert_ne!(fallback.port(), port);
        if v6 {
            assert!(sockets.iter().any(|a| a.is_ipv6() && a.port() == port));
        }
        ep.close().await;
        assert!(UdpSocket::bind(fallback).is_ok(), "closed endpoint kept its fallback port");
        if v6 {
            assert!(UdpSocket::bind((Ipv6Addr::LOCALHOST, port)).is_ok(), "closed endpoint kept its preferred port");
        }
        // An explicit nonzero bind retains its existing strict semantics.
        assert!(Endpoint::builder(presets::Minimal).clear_ip_transports()
            .bind_addr((Ipv4Addr::LOCALHOST, port)).unwrap()
            .prefer_udp_port(port).bind().await.is_err());
    }

    #[tokio::test]
    async fn issue32_fresh_viewer_authenticates_on_loopback_without_relay() {
        // The peer listens only on loopback and is not a running user's node.
        let peer = Endpoint::builder(presets::Minimal).clear_ip_transports()
            .bind_addr("127.0.0.1:0").unwrap().alpns(vec![ALPN.to_vec()])
            .relay_mode(RelayMode::Disabled).bind().await.unwrap();
        let target = dial_addr(peer.id(), &peer.bound_sockets(), &[]);
        let start = std::time::Instant::now();
        let viewer = endpoint(SecretKey::generate(), &Relays::default(), true).await.unwrap();
        let setup = start.elapsed();
        let start = std::time::Instant::now();
        let (outgoing, incoming) = tokio::time::timeout(Duration::from_secs(5), async {
            tokio::join!(viewer.connect(target, ALPN), async { peer.accept().await.unwrap().await })
        }).await.unwrap();
        let outgoing = outgoing.unwrap();
        let incoming = incoming.unwrap();
        assert_eq!(outgoing.remote_id(), peer.id());
        assert_eq!(incoming.remote_id(), viewer.id());
        assert_eq!(selected_path(&outgoing).0, PathKind::Direct);
        eprintln!("issue32: viewer endpoint={setup:?}, authenticated loopback={:?}", start.elapsed());
        outgoing.close(0u32.into(), b"done");
        drop(incoming);
        tokio::join!(viewer.close(), peer.close());
    }

    #[test]
    fn same_prefix_matches_the_home_64() {
        let a: std::net::Ipv6Addr = "240e:3bd:32a0:1340:1::5".parse().unwrap();
        let b: std::net::Ipv6Addr = "240e:3bd:32a0:1340:6ea9:960c:2d52:d17b".parse().unwrap();
        let c: std::net::Ipv6Addr = "240e:3bd:32a0:1341::1".parse().unwrap();
        assert!(same_prefix(a, b, 64));
        assert!(!same_prefix(a, c, 64));
        assert!(same_prefix(a, c, 56));
        assert!(!on_own_link("192.168.1.5".parse().unwrap()));
    }

    fn make_stats(cwnd: u64, bw: Option<u64>, lost: u64, events: u64, sent_bytes: u64, rtt_ms: u64) -> PathStats {
        let mut s = PathStats::default();
        s.cwnd = cwnd;
        s.bandwidth_estimate = bw;
        s.lost_packets = lost;
        s.congestion_events = events;
        s.sent_bytes = sent_bytes;
        s.rtt = Duration::from_millis(rtt_ms);
        s
    }

    #[test]
    fn path_kind_maps_direct_private_and_public_relays() {
        let ip = TransportAddr::Ip("192.168.1.5:1234".parse().unwrap());
        let pub_relay = TransportAddr::Relay(public_relays()[0].clone());
        let own_relay = TransportAddr::Relay("https://relay.example.com/".parse().unwrap());
        assert_eq!(path_kind(&ip), PathKind::Direct);
        assert_eq!(path_kind(&pub_relay), PathKind::Public);
        assert_eq!(path_kind(&own_relay), PathKind::Relay);
    }

    #[test]
    fn select_path_congestion_prefers_live_selected_and_breaks_ties_last_wins() {
        assert_eq!(select_path_congestion(std::iter::empty()), None);
        assert_eq!(
            select_path_congestion([
                (true, make_stats(0, Some(10_000_000), 1, 2, 500, 10)),
                (false, make_stats(0, Some(20_000_000), 3, 4, 900, 20)),
            ]),
            None
        );

        // Live selected path returns immediately without visiting later entries.
        let visited = std::cell::Cell::new(0usize);
        let items = [
            (false, make_stats(32_000, Some(50_000_000), 1, 2, 9_000, 5)),
            (true, make_stats(16_000, Some(12_000_000), 3, 4, 1_000, 8)),
            (false, make_stats(64_000, Some(99_000_000), 5, 6, 99_000, 2)),
        ];
        let res = select_path_congestion(items.into_iter().inspect(|_| visited.set(visited.get() + 1)));
        assert_eq!(res, Some((16_000, Some(12_000_000), 3, 4)));
        assert_eq!(visited.get(), 2, "must short-circuit once live selected path is found");

        // Dead selected path falls back to max `sent_bytes`; equal `sent_bytes` picks last.
        let res = select_path_congestion([
            (true, make_stats(0, Some(1_000_000), 0, 0, 99_999, 5)),
            (false, make_stats(10_000, Some(8_000_000), 1, 1, 5_000, 20)),
            (false, make_stats(20_000, Some(15_000_000), 2, 3, 5_000, 25)),
            (false, make_stats(30_000, Some(30_000_000), 4, 5, 4_999, 30)),
        ]);
        assert_eq!(res, Some((20_000, Some(15_000_000), 2, 3)));
    }

    #[test]
    fn select_pacing_path_early_returns_and_preserves_fallback_semantics() {
        // Empty path list.
        let empty: [(bool, PathKind, u64); 0] = [];
        assert_eq!(
            select_pacing_path(empty, |p| p.0, |p| p.1, |_| PathStats::default()),
            (None, PathKind::None, 0.0)
        );

        // Live selected path: short-circuits before trailing paths, and never queries kind on non-selected paths.
        let stats_calls = std::cell::Cell::new(0usize);
        let kind_calls = std::cell::Cell::new(0usize);
        let live_sel = [
            (false, PathKind::Relay, make_stats(20_000, Some(5_000_000), 0, 0, 50_000, 40)),
            (true, PathKind::Direct, make_stats(40_000, Some(80_000_000), 0, 0, 1_000, 4)),
            (false, PathKind::Public, make_stats(60_000, Some(90_000_000), 0, 0, 90_000, 100)),
        ];
        let (bw, kind, rtt) = select_pacing_path(
            live_sel,
            |p| p.0,
            |p| {
                kind_calls.set(kind_calls.get() + 1);
                p.1
            },
            |p| {
                stats_calls.set(stats_calls.get() + 1);
                make_stats(p.2.cwnd, p.2.bandwidth_estimate, p.2.lost_packets, p.2.congestion_events, p.2.sent_bytes, p.2.rtt.as_millis() as u64)
            },
        );
        assert_eq!((bw, kind), (Some(80_000_000), PathKind::Direct));
        assert!((rtt - 4.0).abs() < 1e-6);
        assert_eq!(stats_calls.get(), 2, "must not inspect paths after live selected");
        assert_eq!(kind_calls.get(), 1, "must only resolve path_kind for the selected path");

        // Dead selected path (cwnd == 0): keeps selected kind & rtt, takes fallback bw with last-wins tie-break.
        let dead_sel = [
            (true, PathKind::Direct, make_stats(0, Some(1_000_000), 0, 0, 99_999, 7)),
            (false, PathKind::Relay, make_stats(10_000, Some(12_000_000), 0, 0, 4_000, 35)),
            (false, PathKind::Relay, make_stats(12_000, Some(18_000_000), 0, 0, 4_000, 45)),
        ];
        let (bw, kind, rtt) = select_pacing_path(
            dead_sel,
            |p| p.0,
            |p| p.1,
            |p| make_stats(p.2.cwnd, p.2.bandwidth_estimate, p.2.lost_packets, p.2.congestion_events, p.2.sent_bytes, p.2.rtt.as_millis() as u64),
        );
        assert_eq!((bw, kind), (Some(18_000_000), PathKind::Direct));
        assert!((rtt - 7.0).abs() < 1e-6);

        // No selected path: keeps fallback bw, returns (PathKind::None, 0.0).
        let no_sel = [
            (false, PathKind::Relay, make_stats(10_000, Some(9_000_000), 0, 0, 1_000, 50)),
            (false, PathKind::Direct, make_stats(10_000, None, 0, 0, 2_000, 10)),
        ];
        let (bw, kind, rtt) = select_pacing_path(
            no_sel,
            |p| p.0,
            |p| p.1,
            |p| make_stats(p.2.cwnd, p.2.bandwidth_estimate, p.2.lost_packets, p.2.congestion_events, p.2.sent_bytes, p.2.rtt.as_millis() as u64),
        );
        assert_eq!((bw, kind), (None, PathKind::None));
        assert_eq!(rtt, 0.0);
    }

    #[test]
    fn ipv6_only_own_relay_keeps_dual_stack_public_assist_when_allowed() {
        let sslip_v6: RelayUrl = "https://2001-db8-1-2-3-4-5-6.sslip.io:7843/?rc-cert=test".parse().unwrap();
        let bare_v6: RelayUrl = "https://[2001:db8::7]:7843/?rc-cert=test".parse().unwrap();
        let sslip_v4: RelayUrl = "https://203-0-113-7.sslip.io:7843/?rc-cert=test".parse().unwrap();
        let domain: RelayUrl = "https://relay.example.com:7843/".parse().unwrap();

        assert!(ipv6_only_host(&sslip_v6));
        assert!(ipv6_only_host(&bare_v6));
        assert!(!ipv6_only_host(&sslip_v4));
        assert!(!ipv6_only_host(&domain));

        let r_on = Relays {
            own: vec![sslip_v6.clone()],
            public: true,
            keep: true,
            ..Default::default()
        };
        assert_eq!(ipv4_assist_relay(&r_on), public_relay(3));

        // Even when general public fallback is off, a pure-IPv6 own relay keeps
        // the single `aps1` IPv4 bridge so IPv4-only watches/Wi-Fi are not cut off;
        // dual-stack or non-kept configs add no public relay.
        let r_off = Relays { public: false, ..r_on.clone() };
        assert_eq!(ipv4_assist_relay(&r_off), public_relay(3));
        let r_unkept = Relays { keep: false, ..r_off };
        assert_eq!(ipv4_assist_relay(&r_unkept), None);
        let r_empty = Relays { own: Vec::new(), public: false, keep: true, ..Default::default() };
        assert_eq!(ipv4_assist_relay(&r_empty), None);

        let r_dual = Relays { own: vec![sslip_v6.clone(), sslip_v4], ..r_on };
        assert_eq!(ipv4_assist_relay(&r_dual), None);

        // Redundant bare-IPv6 URLs for the same sslip.io relay IP+port are pruned.
        let bare_same_pinned: RelayUrl =
            "https://[2001:db8:1:2:3:4:5:6]:7843/?rc-cert=test".parse().unwrap();
        let bare_same_unpinned: RelayUrl =
            "https://[2001:db8:1:2:3:4:5:6]:7843/".parse().unwrap();
        let mut urls = vec![
            sslip_v6.clone(),
            bare_same_pinned,
            bare_same_unpinned,
            bare_v6.clone(),
        ];
        assert!(prune_redundant_relay_urls(&mut urls));
        assert_eq!(urls, vec![sslip_v6, bare_v6]);
    }
}
