//! Ephemeral, battery-safe WAN quota bridge for Meonum Watch / Wear OS (`com.meon.watch.bridge.RcWatchNative`).
//!
//! Spins up an `iroh` QUIC endpoint only for the duration of a pairing or quota-pull operation
//! (racing self-hosted `rc-relay`, direct IPv6/NAT hole-punching, and public fallback relays),
//! then closes the endpoint completely so zero background UDP sockets or wakeups remain alive.

use std::{
    fs,
    io::Write,
    net::{IpAddr, Ipv4Addr, SocketAddr},
    path::{Path, PathBuf},
    sync::{Arc, OnceLock},
    time::Duration,
};

use anyhow::{Context, Result, anyhow, bail, ensure};
use bytes::BytesMut;
use iroh::{
    Endpoint, EndpointAddr, EndpointId, RelayConfig, RelayMap, RelayMode, RelayUrl, SecretKey,
    TransportAddr,
    endpoint::{Connection, RecvStream, presets},
};
use jni::{
    JNIEnv, JavaVM,
    objects::{JClass, JObject, JString},
    sys::{jboolean, jstring},
};
use rc_ident::conn_code::{ConnCode, Find};
use rc_net::{
    net::{
        DialResult, connect_with_fallback, is_handshake_abort, is_public_v6,
        meet_transport_config, public_index, public_relay, public_relays, send_file_identity,
    },
    read_msg,
    select::{Prefer, same_relay},
};
use rc_proto::{
    files::{FILES_ALPN, Frame, Kind, Reply, Request},
    proto::{EVENT_ASK, EVENT_REMEMBER, FORM_PHONE, MEET_ALPN, Msg, PLATFORM_ANDROID},
};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use tokio::runtime::Runtime;

const CONFIG_FILE: &str = "watch-config.json";
const CACHE_FILE: &str = "last-quota.json";
const QUOTA_PATH: &str = "@meonbar/watch-quota.json";
const QUOTA_REFRESH_PATH: &str = "@meonbar/watch-quota.json?refresh=1";
const DIAL_TIMEOUT: Duration = Duration::from_secs(18);
const RELAY_ONLINE_WARMUP: Duration = Duration::from_secs(7);
const STREAM_TIMEOUT: Duration = Duration::from_secs(15);
const MAX_QUOTA_BYTES: usize = 512 * 1024;

#[derive(Clone, Debug, Default)]
pub struct WatchNetHints {
    pub proxy_url: Option<String>,
    pub bluetooth_proxy: bool,
}

static RUNTIME: OnceLock<Runtime> = OnceLock::new();

fn runtime() -> Result<&'static Runtime> {
    if let Some(rt) = RUNTIME.get() {
        return Ok(rt);
    }
    let built = tokio::runtime::Builder::new_multi_thread()
        .worker_threads(2)
        .thread_name("rc-watch-io")
        .enable_all()
        .build()
        .context("build tokio runtime")?;
    let _ = RUNTIME.set(built);
    Ok(RUNTIME.get().expect("runtime initialized"))
}

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct WatchConfig {
    pub secret_hex: String,
    pub device_name: String,
    pub host_id: Option<String>,
    pub host_name: Option<String>,
    #[serde(default)]
    pub relays: Vec<String>,
    #[serde(default)]
    pub addrs: Vec<String>,
    #[serde(default)]
    pub handshake_done: bool,
}

fn hex_encode(bytes: &[u8]) -> String {
    const HEX: &[u8; 16] = b"0123456789abcdef";
    let mut out = String::with_capacity(bytes.len() * 2);
    for &b in bytes {
        out.push(HEX[(b >> 4) as usize] as char);
        out.push(HEX[(b & 0x0f) as usize] as char);
    }
    out
}

fn hex_decode_32(s: &str) -> Result<[u8; 32]> {
    let trimmed = s.trim();
    ensure!(trimmed.len() == 64, "invalid secret key length");
    let mut out = [0u8; 32];
    for i in 0..32 {
        out[i] = u8::from_str_radix(&trimmed[i * 2..i * 2 + 2], 16)
            .context("invalid hex in secret key")?;
    }
    Ok(out)
}

fn write_private_atomic(path: &Path, bytes: &[u8]) -> Result<()> {
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent).with_context(|| format!("create dir {}", parent.display()))?;
    }
    let tmp = path.with_extension(format!("tmp.{}", std::process::id()));
    let mut opts = fs::OpenOptions::new();
    opts.write(true).create(true).truncate(true);
    #[cfg(unix)]
    {
        use std::os::unix::fs::OpenOptionsExt;
        opts.mode(0o600);
    }
    let mut f = opts.open(&tmp).with_context(|| format!("open {}", tmp.display()))?;
    f.write_all(bytes)?;
    f.sync_all()?;
    drop(f);
    fs::rename(&tmp, path).with_context(|| format!("rename to {}", path.display()))?;
    Ok(())
}

pub fn load_or_create_config(dir: &Path, default_name: &str) -> Result<(WatchConfig, SecretKey)> {
    let cfg_path = dir.join(CONFIG_FILE);
    if let Ok(raw) = fs::read(&cfg_path)
        && let Ok(mut cfg) = serde_json::from_slice::<WatchConfig>(&raw)
        && let Ok(key_bytes) = hex_decode_32(&cfg.secret_hex)
    {
        let secret = SecretKey::from_bytes(&key_bytes);
        let clean_name = default_name.trim();
        if !clean_name.is_empty() && cfg.device_name.trim().is_empty() {
            cfg.device_name = clean_name.to_owned();
            save_config(dir, &cfg)?;
        }
        return Ok((cfg, secret));
    }
    let secret = SecretKey::generate();
    let name = if default_name.trim().is_empty() {
        "Meonum Watch".to_owned()
    } else {
        default_name.trim().to_owned()
    };
    let cfg = WatchConfig {
        secret_hex: hex_encode(&secret.to_bytes()),
        device_name: name,
        host_id: None,
        host_name: None,
        relays: Vec::new(),
        addrs: Vec::new(),
        handshake_done: false,
    };
    save_config(dir, &cfg)?;
    Ok((cfg, secret))
}

pub fn save_config(dir: &Path, cfg: &WatchConfig) -> Result<()> {
    let data = serde_json::to_vec_pretty(cfg)?;
    write_private_atomic(&dir.join(CONFIG_FILE), &data)
}

fn parse_relays(list: &[String]) -> Vec<RelayUrl> {
    let mut out = Vec::new();
    for item in list {
        for part in item.split([',', ' ']) {
            let t = part.trim();
            if !t.is_empty()
                && let Ok(u) = t.parse::<RelayUrl>()
                && !out.iter().any(|e| same_relay(e, &u))
            {
                out.push(u);
            }
        }
    }
    out
}

fn parse_addrs(list: &[String]) -> Vec<SocketAddr> {
    let mut out = Vec::new();
    for item in list {
        for part in item.split([',', ' ']) {
            let t = part.trim();
            if !t.is_empty()
                && let Ok(a) = t.parse::<SocketAddr>()
                && !out.contains(&a)
            {
                out.push(a);
            }
        }
    }
    out
}

fn is_private_v4(ip: &Ipv4Addr) -> bool {
    let o = ip.octets();
    ip.is_private() || ip.is_link_local() || (o[0] == 100 && (o[1] & 0xc0) == 64)
}

fn source_ip(probe: &str, bind: &str) -> Option<IpAddr> {
    let s = std::net::UdpSocket::bind(bind).ok()?;
    s.connect(probe).ok()?;
    Some(s.local_addr().ok()?.ip())
}

/// True when `url` is statically known to resolve only to IPv6 (a bracketed IPv6 literal
/// or an IPv6-encoded `*.sslip.io` / `*.nip.io` wildcard hostname).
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

fn parse_http_proxy(raw: Option<&str>) -> Option<RelayUrl> {
    let trimmed = raw?.trim();
    if trimmed.is_empty() {
        return None;
    }
    let parsed: RelayUrl = trimmed.parse().ok()?;
    matches!(parsed.scheme(), "http" | "https")
        .then_some(parsed)
        .filter(|u| u.host_str().is_some())
}

fn has_fast_lan_addr(addrs: &[SocketAddr]) -> bool {
    addrs.iter().any(|sa| match sa.ip() {
        IpAddr::V4(v4) => is_private_v4(&v4) || v4.is_loopback(),
        IpAddr::V6(v6) => v6.is_loopback() || (v6.segments()[0] & 0xfe00) == 0xfc00,
    })
}

/// Keeps candidate direct addresses that are actually routable on the watch's active transport:
/// - Over Wear OS Bluetooth companion proxy (`relay_only = true`), raw UDP to external IPs is
///   dropped by `SysProxy`, so direct UDP candidates are skipped cleanly in favor of WebSocket relay.
/// - Private LAN IPv4 addresses are kept only when on the same `/24` subnet.
/// - Public IPv6 addresses are kept only when the watch currently has a global IPv6 route.
pub fn filter_usable_addrs(
    addrs: &[SocketAddr],
    local_v4: Option<IpAddr>,
    has_public_v6: bool,
    relay_only: bool,
) -> Vec<SocketAddr> {
    if relay_only {
        return Vec::new();
    }
    addrs
        .iter()
        .copied()
        .filter(|sa| match sa.ip() {
            IpAddr::V4(v4) if is_private_v4(&v4) => match local_v4 {
                Some(IpAddr::V4(here)) => is_private_v4(&here) && v4.octets()[..3] == here.octets()[..3],
                _ => false,
            },
            IpAddr::V4(_) => local_v4.is_some(),
            IpAddr::V6(v6) => has_public_v6 && is_public_v6(&v6),
        })
        .collect()
}

/// Selects the minimal, reachable relay set for this pull:
/// - Keeps configured self-hosted relays unless they are statically IPv6-only on an IPv4-only
///   watch without an HTTP companion proxy.
/// - When the host uses a self-hosted relay, adds ONLY `aps1` (`public_relay(3)`), matching the
///   Mac host's dual-stack IPv4 bridge without saturating Bluetooth on US/EU public relays.
/// - Marks every chosen relay `.keep_connected()` so WebSocket dialing begins at `Endpoint::bind()`.
pub fn select_watch_relays(
    own_relays: &[RelayUrl],
    has_public_v6: bool,
    has_http_proxy: bool,
) -> Vec<RelayUrl> {
    let mut dial_relays: Vec<RelayUrl> = own_relays
        .iter()
        .filter(|u| !ipv6_only_host(u) || has_public_v6 || has_http_proxy)
        .cloned()
        .collect();

    let has_self_hosted = own_relays.iter().any(|u| public_index(u).is_none());
    if has_self_hosted {
        if let Some(assist) = public_relay(3)
            && !dial_relays.iter().any(|u| same_relay(u, &assist))
        {
            dial_relays.push(assist);
        }
    } else {
        if let Some(assist) = public_relay(3)
            && !dial_relays.iter().any(|u| same_relay(u, &assist))
        {
            dial_relays.push(assist);
        }
        for pr in public_relays() {
            if !dial_relays.iter().any(|u| same_relay(u, &pr)) {
                dial_relays.push(pr);
            }
        }
    }
    dial_relays
}

fn build_ephemeral_relay_map(
    own_relays: &[RelayUrl],
    has_public_v6: bool,
    has_http_proxy: bool,
) -> (RelayMap, Vec<RelayUrl>) {
    let pub_relays = public_relays();
    rc_relay::tls::learn_all(own_relays.iter().chain(pub_relays.iter()));
    let dial_relays = select_watch_relays(own_relays, has_public_v6, has_http_proxy);
    let configs: Vec<RelayConfig> = dial_relays
        .iter()
        .cloned()
        .map(|u| RelayConfig::from(u).keep_connected())
        .collect();
    let map = if configs.is_empty() {
        RelayMap::empty()
    } else {
        RelayMap::from_iter(configs)
    };
    (map, dial_relays)
}

async fn bind_ephemeral_endpoint(
    secret: SecretKey,
    own_relays: &[RelayUrl],
    has_public_v6: bool,
    hints: &WatchNetHints,
) -> Result<(Endpoint, Vec<RelayUrl>)> {
    let proxy = parse_http_proxy(hints.proxy_url.as_deref());
    let (map, dial_relays) = build_ephemeral_relay_map(own_relays, has_public_v6, proxy.is_some());
    let selector = Arc::new(Prefer::new(|u| public_index(u).is_some()));
    let mut builder = Endpoint::builder(presets::Minimal)
        .secret_key(secret)
        .alpns(vec![FILES_ALPN.to_vec(), MEET_ALPN.to_vec()])
        .transport_config(meet_transport_config())
        .ca_tls_config(rc_relay::tls::ca())
        .path_selector(selector)
        .relay_mode(RelayMode::Custom(map));
    if let Some(p) = proxy {
        builder = builder.proxy_url((*p).clone());
    }
    if hints.bluetooth_proxy {
        builder = builder.clear_ip_transports();
    }
    let ep = builder
        .bind()
        .await
        .map_err(|e| anyhow!("bind QUIC endpoint: {e:#}"))?;
    Ok((ep, dial_relays))
}

/// Dials `host_id` without prematurely splitting/aborting slow WAN/Bluetooth WebSocket handshakes.
/// On WAN (no local LAN candidate), waits up to `RELAY_ONLINE_WARMUP` for the relay WebSocket to
/// come online first so QUIC `Initial` packets ride an already-authenticated relay stream.
async fn dial_watch_target(
    ep: &Endpoint,
    host_id: EndpointId,
    usable_addrs: &[SocketAddr],
    dial_relays: &[RelayUrl],
    alpn: &[u8],
    timeout: Duration,
) -> DialResult {
    if usable_addrs.is_empty() && dial_relays.is_empty() {
        return DialResult::TimedOut;
    }
    let start = tokio::time::Instant::now();
    let deadline = start + timeout;

    if !dial_relays.is_empty() && !has_fast_lan_addr(usable_addrs) {
        let warmup = (timeout / 2).min(RELAY_ONLINE_WARMUP);
        let _ = tokio::time::timeout(warmup, ep.online()).await;
    }
    if tokio::time::Instant::now() >= deadline {
        return DialResult::TimedOut;
    }

    // When a fast local LAN candidate exists, preserve rapid LAN->relay fallback via `connect_with_fallback`.
    if has_fast_lan_addr(usable_addrs) {
        let rem = deadline.saturating_duration_since(tokio::time::Instant::now());
        return connect_with_fallback(ep, host_id, usable_addrs, dial_relays, &[], alpn, rem, || None).await.result;
    }

    let transport = usable_addrs
        .iter()
        .copied()
        .map(TransportAddr::Ip)
        .chain(dial_relays.iter().cloned().map(TransportAddr::Relay));
    let target = EndpointAddr::from_parts(host_id, transport);
    match tokio::time::timeout_at(deadline, ep.connect(target, alpn)).await {
        Ok(Ok(conn)) => DialResult::Connected(conn),
        Ok(Err(err)) if !usable_addrs.is_empty() && !dial_relays.is_empty() && is_handshake_abort(&err) => {
            let _ = tokio::time::timeout(Duration::from_millis(120), ep.clear_ip_addrs(host_id)).await;
            if tokio::time::Instant::now() >= deadline {
                return DialResult::Failed(err);
            }
            let relay_only = EndpointAddr::from_parts(
                host_id,
                dial_relays.iter().cloned().map(TransportAddr::Relay),
            );
            match tokio::time::timeout_at(deadline, ep.connect(relay_only, alpn)).await {
                Ok(Ok(conn)) => DialResult::Connected(conn),
                Ok(Err(e2)) => DialResult::Failed(e2),
                Err(_) => DialResult::TimedOut,
            }
        }
        Ok(Err(err)) => DialResult::Failed(err),
        Err(_) => DialResult::TimedOut,
    }
}

async fn meet_exchange(conn: &Connection, hi: &Msg) -> Result<Msg> {
    let (mut send, mut recv) = conn.open_bi().await?;
    send.write_all(&hi.encode()).await?;
    let _ = send.finish();
    let reply = tokio::time::timeout(STREAM_TIMEOUT, read_msg(&mut recv)).await??;
    Ok(reply)
}

fn describe_connection_path(conn: &Connection, own_relays: &[RelayUrl]) -> (&'static str, Option<u64>) {
    let paths = conn.paths();
    let chosen = paths.iter().find(|p| p.is_selected()).or_else(|| paths.iter().next());
    let Some(p) = chosen else {
        return ("relay", None);
    };
    let rtt = {
        let ms = p.stats().rtt.as_millis() as u64;
        if ms > 0 { Some(ms) } else { None }
    };
    let kind = match p.remote_addr() {
        TransportAddr::Ip(_) => "direct",
        TransportAddr::Relay(url) => {
            if own_relays.iter().any(|o| same_relay(o, url)) || public_index(url).is_none() {
                "relay"
            } else {
                "public"
            }
        }
        _ => "relay",
    };
    (kind, rtt)
}

async fn read_file_frame(recv: &mut RecvStream) -> Result<Frame> {
    let mut header = [0u8; 5];
    tokio::time::timeout(STREAM_TIMEOUT, recv.read_exact(&mut header)).await??;
    let mut buf = BytesMut::from(header.as_slice());
    if let Some(frame) = Frame::decode(&mut buf)? {
        return Ok(frame);
    }
    let body_len = u32::from_be_bytes(header[..4].try_into().unwrap()) as usize;
    ensure!(body_len <= MAX_QUOTA_BYTES + 64, "quota frame exceeds limit");
    buf.resize(4 + body_len, 0);
    tokio::time::timeout(STREAM_TIMEOUT, recv.read_exact(&mut buf[5..])).await??;
    Frame::decode(&mut buf)?.context("incomplete file frame")
}

async fn pull_quota_over_conn(conn: &Connection, force_refresh: bool) -> Result<Vec<u8>> {
    send_file_identity(conn, "watch-quota:").await.context("send watch-quota proof")?;
    let (mut send, mut recv) = tokio::time::timeout(STREAM_TIMEOUT, conn.open_bi()).await??;
    let req = Request::GetPath {
        path: if force_refresh { QUOTA_REFRESH_PATH } else { QUOTA_PATH }.to_owned(),
        offset: 0,
    };
    let encoded = req.encode()?.encode()?;
    tokio::time::timeout(STREAM_TIMEOUT, send.write_all(&encoded)).await??;
    send.finish().context("finish request stream")?;

    let first = read_file_frame(&mut recv).await?;
    let expected_len = match Reply::decode(first)? {
        Reply::Ready { len, .. } => len as usize,
        Reply::Error { code, message } => bail!("Mac 拒绝或未就绪 ({code}): {message}"),
        other => bail!("unexpected reply from host: {other:?}"),
    };
    ensure!(expected_len <= MAX_QUOTA_BYTES, "quota snapshot too large ({expected_len} B)");

    let mut out = Vec::with_capacity(expected_len);
    loop {
        let frame = read_file_frame(&mut recv).await?;
        match frame.kind {
            Kind::Data => {
                ensure!(out.len() + frame.payload.len() <= MAX_QUOTA_BYTES, "quota data overflow");
                out.extend_from_slice(&frame.payload);
            }
            Kind::Finish => break,
            Kind::Error => {
                if let Ok(Reply::Error { code, message }) = Reply::decode(frame) {
                    bail!("传输中断 ({code}): {message}");
                }
                bail!("remote transfer error");
            }
            other => bail!("unexpected data frame {other:?}"),
        }
    }
    ensure!(out.len() == expected_len, "truncated quota snapshot ({} / {})", out.len(), expected_len);
    Ok(out)
}

fn probe_local_routes() -> (Option<IpAddr>, bool) {
    let local_v4 = source_ip("1.1.1.1:53", "0.0.0.0:0");
    let has_public_v6 = matches!(
        source_ip("[2606:4700:4700::1111]:53", "[::]:0"),
        Some(IpAddr::V6(v6)) if is_public_v6(&v6)
    );
    (local_v4, has_public_v6)
}

pub async fn pair_with_code_async(dir: &Path, raw_code: &str, hints: WatchNetHints) -> Result<Value> {
    let trimmed = raw_code.trim();
    let cc = ConnCode::decode(trimmed).map_err(|e| anyhow!("连接码无效: {e}"))?;
    let (mut cfg, secret) = load_or_create_config(dir, "Meonum Watch")?;
    let (local_v4, has_public_v6) = probe_local_routes();
    let has_http_proxy = parse_http_proxy(hints.proxy_url.as_deref()).is_some();

    let mut relay_urls: Vec<RelayUrl> = Vec::new();
    match &cc.find {
        Find::Relay(urls) => {
            rc_relay::tls::learn_all(urls);
            let reachable_meet_urls: Vec<RelayUrl> = urls
                .iter()
                .filter(|u| public_index(u).is_none() && (!ipv6_only_host(u) || has_public_v6 || has_http_proxy))
                .cloned()
                .collect();
            if !reachable_meet_urls.is_empty() && !hints.bluetooth_proxy {
                let _ = tokio::time::timeout(
                    Duration::from_secs(5),
                    rc_relay::client::meet(
                        &reachable_meet_urls,
                        &secret,
                        &cfg.device_name,
                        &rc_relay::tls::ca(),
                        cc.device,
                        cc.token,
                    ),
                )
                .await;
            }
            relay_urls.extend(urls.iter().cloned());
        }
        Find::Public(n) => {
            if let Some(u) = public_relay(*n) {
                relay_urls.push(u);
            }
        }
        Find::Nowhere => {}
    }

    let (ep, dial_relays) = bind_ephemeral_endpoint(secret, &relay_urls, has_public_v6, &hints).await?;
    let direct_addrs = filter_usable_addrs(&cc.addrs, local_v4, has_public_v6, hints.bluetooth_proxy);

    let dial_res = dial_watch_target(
        &ep,
        cc.device,
        &direct_addrs,
        &dial_relays,
        MEET_ALPN,
        DIAL_TIMEOUT,
    )
    .await;

    let result = async {
        let conn = match dial_res {
            DialResult::Connected(c) => c,
            DialResult::Failed(e) => bail!("无法连接 Mac: {e}"),
            DialResult::TimedOut => bail!("连接 Mac 超时，请确认电脑在线"),
        };
        let home_csv = relay_urls.iter().map(ToString::to_string).collect::<Vec<_>>().join(",");
        let hi = Msg::MeetHi {
            name: cfg.device_name.clone(),
            home: home_csv,
            token: Some(cc.token),
            event: EVENT_ASK,
            platform: PLATFORM_ANDROID,
            form: FORM_PHONE,
            version: env!("CARGO_PKG_VERSION").to_owned(),
            direct_wan_candidates: Vec::new(),
        };
        match meet_exchange(&conn, &hi).await? {
            Msg::MeetWelcome { name, home, .. } => {
                let mut merged_relays = relay_urls.clone();
                for r in parse_relays(&[home]) {
                    if !merged_relays.iter().any(|e| same_relay(e, &r)) {
                        merged_relays.push(r);
                    }
                }
                cfg.host_id = Some(cc.device.to_string());
                cfg.host_name = Some(if name.trim().is_empty() { "Mac".to_owned() } else { name });
                cfg.relays = merged_relays.iter().map(ToString::to_string).collect();
                cfg.addrs = cc.addrs.iter().map(ToString::to_string).collect();
                cfg.handshake_done = true;
                save_config(dir, &cfg)?;
                conn.close(0u32.into(), b"paired");
                Ok(json!({
                    "ok": true,
                    "watchId": ep.id().to_string(),
                    "hostId": cfg.host_id,
                    "hostName": cfg.host_name,
                }))
            }
            Msg::MeetRefuse { reason } => {
                conn.close(0u32.into(), b"refused");
                bail!("连接码被拒绝 (错误码 {reason})")
            }
            _ => {
                conn.close(0u32.into(), b"unexpected");
                bail!("握手响应异常")
            }
        }
    }
    .await;

    ep.close().await;
    result
}

pub async fn configure_host_async(
    dir: &Path,
    host_id_str: &str,
    host_name_str: &str,
    relays_csv: &str,
    addrs_csv: &str,
) -> Result<Value> {
    let host_id: EndpointId = host_id_str.trim().parse().context("无效的 Mac 设备 ID")?;
    let (mut cfg, secret) = load_or_create_config(dir, "Meonum Watch")?;
    let own_relays = parse_relays(&[relays_csv.to_owned()]);
    let addrs = parse_addrs(&[addrs_csv.to_owned()]);

    cfg.host_id = Some(host_id.to_string());
    if !host_name_str.trim().is_empty() {
        cfg.host_name = Some(host_name_str.trim().to_owned());
    } else if cfg.host_name.is_none() {
        cfg.host_name = Some("Mac".to_owned());
    }
    cfg.relays = own_relays.iter().map(ToString::to_string).collect();
    cfg.addrs = addrs.iter().map(ToString::to_string).collect();
    cfg.handshake_done = false;
    save_config(dir, &cfg)?;

    let watch_id = secret.public().to_string();

    // Perform best-effort MEET_ALPN introduction so the Mac host learns the watch device name immediately.
    let (local_v4, has_public_v6) = probe_local_routes();
    let hints = WatchNetHints::default();
    if let Ok((ep, dial_relays)) = bind_ephemeral_endpoint(secret, &own_relays, has_public_v6, &hints).await {
        let usable = filter_usable_addrs(&addrs, local_v4, has_public_v6, false);
        let dial_res = dial_watch_target(
            &ep,
            host_id,
            &usable,
            &dial_relays,
            MEET_ALPN,
            Duration::from_secs(8),
        )
        .await;
        if let DialResult::Connected(conn) = dial_res {
            let hi = Msg::MeetHi {
                name: cfg.device_name.clone(),
                home: cfg.relays.join(","),
                token: None,
                event: EVENT_REMEMBER,
                platform: PLATFORM_ANDROID,
                form: FORM_PHONE,
                version: env!("CARGO_PKG_VERSION").to_owned(),
                direct_wan_candidates: Vec::new(),
            };
            if let Ok(Msg::MeetWelcome { name, home, .. }) = meet_exchange(&conn, &hi).await {
                if !name.trim().is_empty() {
                    cfg.host_name = Some(name);
                }
                let mut merged = own_relays.clone();
                for r in parse_relays(&[home]) {
                    if !merged.iter().any(|e| same_relay(e, &r)) {
                        merged.push(r);
                    }
                }
                cfg.relays = merged.iter().map(ToString::to_string).collect();
                cfg.handshake_done = true;
                let _ = save_config(dir, &cfg);
            }
            conn.close(0u32.into(), b"configured");
        }
        ep.close().await;
    }

    Ok(json!({
        "ok": true,
        "watchId": watch_id,
        "hostId": cfg.host_id,
        "hostName": cfg.host_name,
        "handshakeDone": cfg.handshake_done,
    }))
}

pub async fn fetch_quota_async(dir: &Path, force_refresh: bool, hints: WatchNetHints) -> Result<Value> {
    let (mut cfg, secret) = load_or_create_config(dir, "Meonum Watch")?;
    let host_str = cfg.host_id.clone().context("尚未绑定电脑，请先配对")?;
    let host_id: EndpointId = host_str.parse().context("已保存的电脑 ID 格式无效")?;
    let own_relays = parse_relays(&cfg.relays);
    let saved_addrs = parse_addrs(&cfg.addrs);

    let (local_v4, has_public_v6) = probe_local_routes();
    let (ep, dial_relays) = bind_ephemeral_endpoint(secret, &own_relays, has_public_v6, &hints).await?;
    let usable_addrs = filter_usable_addrs(&saved_addrs, local_v4, has_public_v6, hints.bluetooth_proxy);

    let res = async {
        let dial_res = dial_watch_target(
            &ep,
            host_id,
            &usable_addrs,
            &dial_relays,
            FILES_ALPN,
            DIAL_TIMEOUT,
        )
        .await;

        let conn = match dial_res {
            DialResult::Connected(c) => c,
            DialResult::Failed(e) => bail!("全网连接失败: {e}"),
            DialResult::TimedOut => bail!("连接超时，电脑可能已休眠离线"),
        };

        let (path_kind, rtt_ms) = describe_connection_path(&conn, &own_relays);
        let bytes = pull_quota_over_conn(&conn, force_refresh).await;
        conn.close(0u32.into(), b"quota-done");
        let bytes = bytes?;

        let parsed: Value = serde_json::from_slice(&bytes).context("额度快照 JSON 解析失败")?;
        let _ = write_private_atomic(&dir.join(CACHE_FILE), &bytes);

        // Best-effort post-pull MEET_ALPN introduction on the already-warm endpoint if never completed,
        // so quota delivery is never delayed behind device-name sync.
        if !cfg.handshake_done {
            if let DialResult::Connected(mconn) = dial_watch_target(
                &ep,
                host_id,
                &usable_addrs,
                &dial_relays,
                MEET_ALPN,
                Duration::from_secs(4),
            )
            .await
            {
                let hi = Msg::MeetHi {
                    name: cfg.device_name.clone(),
                    home: cfg.relays.join(","),
                    token: None,
                    event: EVENT_REMEMBER,
                    platform: PLATFORM_ANDROID,
                    form: FORM_PHONE,
                    version: env!("CARGO_PKG_VERSION").to_owned(),
                    direct_wan_candidates: Vec::new(),
                };
                if let Ok(Msg::MeetWelcome { name, home, .. }) = meet_exchange(&mconn, &hi).await {
                    if !name.trim().is_empty() {
                        cfg.host_name = Some(name);
                    }
                    let mut merged = own_relays.clone();
                    for r in parse_relays(&[home]) {
                        if !merged.iter().any(|e| same_relay(e, &r)) {
                            merged.push(r);
                        }
                    }
                    cfg.relays = merged.iter().map(ToString::to_string).collect();
                    cfg.handshake_done = true;
                    let _ = save_config(dir, &cfg);
                }
                mconn.close(0u32.into(), b"hello-done");
            }
        }

        Ok(json!({
            "ok": true,
            "pathKind": path_kind,
            "rttMs": rtt_ms,
            "hostName": cfg.host_name,
            "payload": parsed,
        }))
    }
    .await;

    ep.close().await;
    res
}

// MARK: - Android JNI Entrypoints (`com.meon.watch.bridge.RcWatchNative`)

fn jstr(env: &mut JNIEnv<'_>, s: JString<'_>) -> String {
    if s.is_null() {
        return String::new();
    }
    env.get_string(&s).map(|v| v.into()).unwrap_or_default()
}

fn to_jstring(env: &mut JNIEnv<'_>, text: &str) -> jstring {
    env.new_string(text)
        .map(|s| s.into_raw())
        .unwrap_or(std::ptr::null_mut())
}

fn json_err(e: anyhow::Error) -> String {
    json!({
        "ok": false,
        "error": format!("{e:#}"),
    })
    .to_string()
}

fn install_dns_context(env: &mut JNIEnv<'_>, vm: &JavaVM, app_context: &JObject<'_>) {
    static ONCE: std::sync::Once = std::sync::Once::new();
    #[cfg(target_os = "android")]
    ONCE.call_once(|| {
        let Ok(ctx) = env.new_global_ref(app_context) else {
            log::warn!("failed to retain global application context for Android DNS");
            return;
        };
        let raw_ctx = ctx.as_obj().as_raw().cast::<std::ffi::c_void>();
        std::mem::forget(ctx);
        // SAFETY: `JavaVM` lives for the entire process and `ctx` is an immortal global ref.
        unsafe { iroh::dns::install_android_jni_context(vm.get_java_vm_pointer().cast(), raw_ctx) };
    });
    #[cfg(not(target_os = "android"))]
    let _ = (&ONCE, env, vm, app_context);
}

#[unsafe(no_mangle)]
pub extern "system" fn Java_com_meon_watch_bridge_RcWatchNative_nativeInit(
    mut env: JNIEnv<'_>,
    _cls: JClass<'_>,
    app_context: JObject<'_>,
    files_dir: JString<'_>,
    device_name: JString<'_>,
) -> jstring {
    #[cfg(target_os = "android")]
    {
        android_logger::init_once(
            android_logger::Config::default()
                .with_max_level(log::LevelFilter::Info)
                .with_tag("meon-watch"),
        );
    }
    if let Ok(vm) = env.get_java_vm() {
        install_dns_context(&mut env, &vm, &app_context);
    }
    let dir = PathBuf::from(jstr(&mut env, files_dir));
    let name = jstr(&mut env, device_name);
    let out = match load_or_create_config(&dir, &name) {
        Ok((cfg, secret)) => json!({
            "ok": true,
            "watchId": secret.public().to_string(),
            "paired": cfg.host_id.is_some(),
            "hostId": cfg.host_id,
            "hostName": cfg.host_name,
            "relayCount": cfg.relays.len(),
        })
        .to_string(),
        Err(e) => json_err(e),
    };
    to_jstring(&mut env, &out)
}

#[unsafe(no_mangle)]
pub extern "system" fn Java_com_meon_watch_bridge_RcWatchNative_nativeGetStatus(
    mut env: JNIEnv<'_>,
    _cls: JClass<'_>,
    files_dir: JString<'_>,
) -> jstring {
    let dir = PathBuf::from(jstr(&mut env, files_dir));
    let out = match load_or_create_config(&dir, "Meonum Watch") {
        Ok((cfg, secret)) => {
            let cached = fs::read_to_string(dir.join(CACHE_FILE))
                .ok()
                .and_then(|s| serde_json::from_str::<Value>(&s).ok());
            json!({
                "ok": true,
                "watchId": secret.public().to_string(),
                "paired": cfg.host_id.is_some(),
                "hostId": cfg.host_id,
                "hostName": cfg.host_name,
                "relayCount": cfg.relays.len(),
                "cachedPayload": cached,
            })
            .to_string()
        }
        Err(e) => json_err(e),
    };
    to_jstring(&mut env, &out)
}

#[unsafe(no_mangle)]
pub extern "system" fn Java_com_meon_watch_bridge_RcWatchNative_nativeConfigureHost(
    mut env: JNIEnv<'_>,
    _cls: JClass<'_>,
    files_dir: JString<'_>,
    host_id: JString<'_>,
    host_name: JString<'_>,
    relays_csv: JString<'_>,
    addrs_csv: JString<'_>,
) -> jstring {
    let dir = PathBuf::from(jstr(&mut env, files_dir));
    let hid = jstr(&mut env, host_id);
    let hname = jstr(&mut env, host_name);
    let relays = jstr(&mut env, relays_csv);
    let addrs = jstr(&mut env, addrs_csv);
    let out = match runtime().and_then(|rt| {
        rt.block_on(configure_host_async(&dir, &hid, &hname, &relays, &addrs))
    }) {
        Ok(v) => v.to_string(),
        Err(e) => json_err(e),
    };
    to_jstring(&mut env, &out)
}

#[unsafe(no_mangle)]
pub extern "system" fn Java_com_meon_watch_bridge_RcWatchNative_nativePairWithCode(
    mut env: JNIEnv<'_>,
    _cls: JClass<'_>,
    files_dir: JString<'_>,
    code_text: JString<'_>,
    proxy_url: JString<'_>,
    bluetooth_proxy: jboolean,
) -> jstring {
    let dir = PathBuf::from(jstr(&mut env, files_dir));
    let code = jstr(&mut env, code_text);
    let proxy = jstr(&mut env, proxy_url);
    let hints = WatchNetHints {
        proxy_url: (!proxy.trim().is_empty()).then_some(proxy),
        bluetooth_proxy: bluetooth_proxy != 0,
    };
    let out = match runtime().and_then(|rt| rt.block_on(pair_with_code_async(&dir, &code, hints))) {
        Ok(v) => v.to_string(),
        Err(e) => json_err(e),
    };
    to_jstring(&mut env, &out)
}

#[unsafe(no_mangle)]
pub extern "system" fn Java_com_meon_watch_bridge_RcWatchNative_nativeFetchQuota(
    mut env: JNIEnv<'_>,
    _cls: JClass<'_>,
    files_dir: JString<'_>,
    force_refresh: jboolean,
    proxy_url: JString<'_>,
    bluetooth_proxy: jboolean,
) -> jstring {
    let dir = PathBuf::from(jstr(&mut env, files_dir));
    let force = force_refresh != 0;
    let proxy = jstr(&mut env, proxy_url);
    let hints = WatchNetHints {
        proxy_url: (!proxy.trim().is_empty()).then_some(proxy),
        bluetooth_proxy: bluetooth_proxy != 0,
    };
    let out = match runtime().and_then(|rt| rt.block_on(fetch_quota_async(&dir, force, hints))) {
        Ok(v) => v.to_string(),
        Err(e) => json_err(e),
    };
    to_jstring(&mut env, &out)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn config_persists_stable_keypair_and_filters_addrs_and_relays_by_transport() {
        let tmp = std::env::temp_dir().join(format!("rc-watch-test-{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp);
        let (cfg1, key1) = load_or_create_config(&tmp, "Meonum Watch").unwrap();
        let (cfg2, key2) = load_or_create_config(&tmp, "Ignored").unwrap();
        assert_eq!(key1.public(), key2.public());
        assert_eq!(cfg1.device_name, "Meonum Watch");
        assert_eq!(cfg2.device_name, "Meonum Watch");

        let addrs: Vec<SocketAddr> = vec![
            "10.0.2.10:51234".parse().unwrap(),
            "198.51.100.42:14409".parse().unwrap(),
            "[2001:db8:1:2::1]:60479".parse().unwrap(),
            "[fe80::1]:60479".parse().unwrap(),
        ];
        // Dual-stack mobile hotspot (`192.168.43.x` + public IPv6): keeps WAN IPv4 + public IPv6.
        let hotspot_dual = filter_usable_addrs(&addrs, Some("192.168.43.10".parse().unwrap()), true, false);
        assert_eq!(hotspot_dual.len(), 2);
        assert!(hotspot_dual.contains(&"198.51.100.42:14409".parse().unwrap()));
        assert!(hotspot_dual.contains(&"[2001:db8:1:2::1]:60479".parse().unwrap()));

        // IPv4-only outdoor Wi-Fi (`has_public_v6 = false`): strips unreachable IPv6 as well as foreign LAN.
        let wifi_v4_only = filter_usable_addrs(&addrs, Some("172.20.10.4".parse().unwrap()), false, false);
        assert_eq!(wifi_v4_only, vec!["198.51.100.42:14409".parse::<SocketAddr>().unwrap()]);

        // Wear OS Bluetooth companion proxy (`relay_only = true`): drops all raw UDP direct candidates.
        let bt_proxy = filter_usable_addrs(&addrs, Some("192.168.43.10".parse().unwrap()), false, true);
        assert!(bt_proxy.is_empty());

        // On home Wi-Fi (`10.0.2.20` + IPv6), home LAN `10.0.2.10` is retained too.
        let home = filter_usable_addrs(&addrs, Some("10.0.2.20".parse().unwrap()), true, false);
        assert_eq!(home.len(), 3);

        // Relay pruning: pure-IPv6 self-hosted relay on IPv4-only Bluetooth proxy narrows strictly to `aps1`.
        let v6_own: RelayUrl = "https://2001-db8-1-2-3-4-5-6.sslip.io:7843/?rc-cert=test"
            .parse()
            .unwrap();
        assert!(ipv6_only_host(&v6_own));
        let v4_only_relays = select_watch_relays(std::slice::from_ref(&v6_own), false, false);
        assert_eq!(v4_only_relays, vec![public_relay(3).unwrap()]);

        // When IPv6 or an HTTP proxy is available, self-hosted relay stays primary ahead of `aps1`.
        let dual_relays = select_watch_relays(std::slice::from_ref(&v6_own), true, false);
        assert_eq!(dual_relays, vec![v6_own.clone(), public_relay(3).unwrap()]);
        let proxied_relays = select_watch_relays(std::slice::from_ref(&v6_own), false, true);
        assert_eq!(proxied_relays, vec![v6_own, public_relay(3).unwrap()]);

        let _ = fs::remove_dir_all(&tmp);
    }

    #[tokio::test]
    async fn bluetooth_proxy_mode_binds_pure_relay_endpoint_without_udp_sockets() {
        let secret = SecretKey::generate();
        let v6_own: RelayUrl = "https://2001-db8-1-2-3-4-5-6.sslip.io:7843/?rc-cert=test"
            .parse()
            .unwrap();
        let hints = WatchNetHints {
            proxy_url: None,
            bluetooth_proxy: true,
        };
        let (ep, dial_relays) = bind_ephemeral_endpoint(secret, &[v6_own], false, &hints)
            .await
            .expect("bind pure-relay endpoint");
        assert!(ep.bound_sockets().is_empty(), "bluetooth proxy mode must not bind raw UDP sockets");
        assert_eq!(dial_relays, vec![public_relay(3).unwrap()]);
        ep.close().await;
    }

    #[tokio::test]
    #[ignore = "live WAN relay roundtrip verification"]
    async fn live_wan_bluetooth_proxy_simulation_fetches_quota_over_relay_only() {
        use rc_net::net::read_file_identity;
        let host_key = SecretKey::generate();
        let assist = public_relay(3).unwrap();
        let host_map = RelayMap::from_iter([RelayConfig::from(assist.clone()).keep_connected()]);
        let host_ep = Endpoint::builder(presets::Minimal)
            .secret_key(host_key.clone())
            .alpns(vec![FILES_ALPN.to_vec(), MEET_ALPN.to_vec()])
            .transport_config(meet_transport_config())
            .ca_tls_config(rc_relay::tls::ca())
            .relay_mode(RelayMode::Custom(host_map))
            .clear_ip_transports()
            .bind()
            .await
            .unwrap();
        tokio::time::timeout(Duration::from_secs(8), host_ep.online()).await.unwrap();

        let host_id = host_ep.id();
        let server_task = tokio::spawn(async move {
            while let Some(inc) = host_ep.accept().await {
                let conn = inc.await.unwrap();
                if conn.alpn() == FILES_ALPN {
                    let proof = read_file_identity(&conn).await.unwrap();
                    assert_eq!(proof, "watch-quota:");
                    let (mut send, mut recv) = conn.accept_bi().await.unwrap();
                    let req_frame = read_file_frame(&mut recv).await.unwrap();
                    let req = Request::decode(req_frame).unwrap();
                    assert!(matches!(req, Request::GetPath { path, .. } if path == QUOTA_REFRESH_PATH));
                    let body = br#"{"hostName":"Mac WAN Test","generatedAtEpochMs":1797687000000,"providers":[]}"#;
                    let ready = Reply::Ready {
                        len: body.len() as u64,
                        modified_ms: 0,
                        resume_offset: 0,
                    }
                    .encode()
                    .unwrap()
                    .encode()
                    .unwrap();
                    send.write_all(&ready).await.unwrap();
                    let data = Frame { kind: Kind::Data, payload: body.as_slice().into() }.encode().unwrap();
                    send.write_all(&data).await.unwrap();
                    let fin = Frame { kind: Kind::Finish, payload: Default::default() }.encode().unwrap();
                    send.write_all(&fin).await.unwrap();
                    let _ = send.finish();
                    conn.closed().await;
                    break;
                }
            }
            host_ep.close().await;
        });

        let tmp = std::env::temp_dir().join(format!("rc-watch-wan-live-{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp);
        let (mut cfg, _) = load_or_create_config(&tmp, "Meonum Watch").unwrap();
        cfg.host_id = Some(host_id.to_string());
        cfg.host_name = Some("Mac".to_owned());
        // Deliberately configure ONLY an unreachable IPv6-only self-hosted relay + stale LAN IP!
        cfg.relays = vec!["https://2001-db8-1-2-3-4-5-6.sslip.io:7843/?rc-cert=test".into()];
        cfg.addrs = vec!["10.0.2.10:47820".into()];
        cfg.handshake_done = true;
        save_config(&tmp, &cfg).unwrap();

        let res = fetch_quota_async(
            &tmp,
            true,
            WatchNetHints {
                proxy_url: None,
                bluetooth_proxy: true,
            },
        )
        .await
        .expect("WAN relay-only fetch must succeed");
        assert_eq!(res["ok"], true);
        assert_eq!(res["pathKind"], "public");
        assert_eq!(res["payload"]["hostName"], "Mac WAN Test");

        server_task.await.unwrap();
        let _ = fs::remove_dir_all(&tmp);
    }
}
