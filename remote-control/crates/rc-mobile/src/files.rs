//! Mobile UI input contract. Local paths must come from native file pickers or private staging.

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum Operation {
    SendFiles,
    SendText,
    PullFiles,
    AcceptFiles,
    DeclineFiles,
    ListRemoteDir,
    PullRemoteFiles,
}

pub const PENDING_CALLBACK: &str = "onFilePending";
pub const TRANSFERS_CALLBACK: &str = "onFileTransfersUpdated";
pub const REMOTE_DIR_CALLBACK: &str = "onRemoteDir";

use super::{Engine, Inner, PeerState, PeerStatus, own_map_urls};
use crate::net_util;
use anyhow::{Context, Result, anyhow, bail, ensure};
use bytes::{Bytes, BytesMut};
use iroh::{EndpointId, SecretKey, endpoint::{Connection, ConnectionError, RecvStream, SendStream}};
use rc_proto::files::{
    EntryKind, FILES_ALPN, FilePath, Frame, Kind, MAX_CHUNK, Offer, Reply, Request, path_parts, validate_text,
};
use serde_json::{Value, json};
use std::{
    collections::{BTreeMap, BTreeSet, VecDeque}, io::ErrorKind, path::{Path, PathBuf},
    sync::Arc, time::{Duration, UNIX_EPOCH},
};
use tokio::{
    fs, io::{AsyncReadExt, AsyncSeekExt, AsyncWriteExt},
    sync::{Mutex, mpsc, oneshot}, time::timeout,
};

fn new_id() -> u128 {
    u128::from_be_bytes(SecretKey::generate().to_bytes()[..16].try_into().unwrap())
}

fn hex_id(id: &Value) -> Result<u128> {
    let text = id.as_str().context("missing file transfer id")?;
    ensure!(text.len() == 32 && text.bytes().all(|b| b.is_ascii_hexdigit()), "invalid file transfer id");
    Ok(u128::from_str_radix(text, 16)?)
}

#[derive(Clone, Debug, serde::Deserialize)]
pub(super) struct RemotePullInput {
    path: String,
    name: String,
}

enum Transfer {
    Send(Vec<PathBuf>),
    Text(String),
    Pull(Vec<Offer>, Option<PathBuf>),
    PullRemote(Vec<RemotePullInput>, PathBuf),
}

pub(super) enum Command {
    Check(bool),
    Send(u128, Vec<PathBuf>),
    SendText(u128, String),
    Pull(u128, u128, Option<PathBuf>),
    PullRemote(u128, Vec<RemotePullInput>, PathBuf),
    ListDir { req_id: String, path: String, show_hidden: bool },
    Accept(u128, Vec<PathBuf>, Vec<u128>),
    Decline(u128),
    Progress { id: u128, done_bytes: u64, total_bytes: u64 },
    Finished { id: u128, result: Option<Result<()>>, output: Output, preview_only: bool },
    Refresh,
    Stop,
}

pub(super) type Handle = mpsc::UnboundedSender<Command>;

impl PeerState {
    fn file_queue(&mut self, inner: &Arc<Inner>, peer: EndpointId, rt: &tokio::runtime::Handle) -> &Handle {
        self.files.get_or_insert_with(|| {
            let (tx, rx) = mpsc::unbounded_channel();
            rt.spawn(queue(Arc::new(Client::new(inner, peer)), tx.downgrade(), rx));
            tx
        })
    }

    pub(super) fn file_hint(&mut self, inner: &Arc<Inner>, peer: EndpointId, event: u8) {
        if event == rc_proto::proto::EVENT_FILES_PENDING && matches!(self.status, PeerStatus::Online { .. }) {
            let _ = self.file_queue(inner, peer, &tokio::runtime::Handle::current()).send(Command::Check(true));
        } else {
            self.clear_file_hint();
        }
    }

    pub(super) fn file_peer_offline(&mut self) {
        self.status = PeerStatus::Offline;
        self.clear_file_hint();
    }

    fn clear_file_hint(&self) {
        if let Some(tx) = &self.files {
            let _ = tx.send(Command::Check(false));
        }
    }
}

impl Engine {
    pub fn file_operation(&self, operation: Operation, json: &str) -> Result<()> {
        let mut value: Value = serde_json::from_str(json)?;
        let peer = value["peer"].as_str().context("missing peer")?.parse::<EndpointId>()?;
        let id = || hex_id(&value["id"]);
        let command = match operation {
            Operation::SendFiles => {
                let id = id()?;
                let inputs: Vec<PathBuf> = serde_json::from_value(value["sources"].take())?;
                ensure!(!inputs.is_empty() && inputs.iter().all(|p| p.is_absolute()), "expected local file paths");
                Command::Send(id, inputs)
            }
            Operation::SendText => {
                let id = id()?;
                let text: String = serde_json::from_value(value["text"].take())?;
                validate_text(&text)?;
                Command::SendText(id, text)
            }
            Operation::PullFiles => {
                let dest = value.get("dest").map(|v| {
                    let path = PathBuf::from(v.as_str().context("expected local directory")?);
                    ensure!(path.is_absolute(), "expected local directory");
                    Ok::<_, anyhow::Error>(path)
                }).transpose()?;
                Command::Pull(id()?, hex_id(&value["batch"])?, dest)
            }
            Operation::DeclineFiles => Command::Decline(hex_id(&value["batch"])?),
            Operation::AcceptFiles => {
                let id = id()?;
                let texts = match value.get("texts") {
                    Some(v) => v.as_array().context("expected text ids")?.iter().map(hex_id).collect::<Result<_>>()?,
                    None => Vec::new(),
                };
                let paths = value.get_mut("paths").map(|v| serde_json::from_value(v.take())).transpose()?.unwrap_or_default();
                Command::Accept(id, paths, texts)
            }
            Operation::ListRemoteDir => {
                let req_id = value["reqId"].as_str().unwrap_or_default().to_owned();
                let path = value["path"].as_str().unwrap_or_default().to_owned();
                ensure!(!path.contains('\0') && path.len() <= rc_proto::files::MAX_PATH, "invalid remote path");
                let show_hidden = value["showHidden"].as_bool().unwrap_or(false);
                Command::ListDir { req_id, path, show_hidden }
            }
            Operation::PullRemoteFiles => {
                let id = id()?;
                let dest = PathBuf::from(value["dest"].as_str().context("expected local directory")?);
                ensure!(dest.is_absolute(), "expected local directory");
                let items: Vec<RemotePullInput> = serde_json::from_value(value["items"].take())?;
                ensure!(
                    !items.is_empty()
                        && items.iter().all(|i| {
                            !i.path.is_empty()
                                && !i.path.contains('\0')
                                && !i.name.is_empty()
                                && path_parts(&i.name).is_ok_and(|mut p| p.next().is_some() && p.next().is_none())
                        }),
                    "invalid remote pull items"
                );
                Command::PullRemote(id, items, dest)
            }
        };
        let mut peers = self.inner.peers.lock().unwrap();
        let p = peers.get_mut(&peer).context("unknown file peer")?;
        if matches!(
            operation,
            Operation::SendFiles
                | Operation::SendText
                | Operation::PullFiles
                | Operation::ListRemoteDir
                | Operation::PullRemoteFiles
        ) && (!matches!(p.status, PeerStatus::Online { .. }) || p.conn.as_ref().is_none_or(|c| c.close_reason().is_some()))
        {
            tracing::warn!(?operation, peer = %peer.fmt_short(), "file_operation: peer offline");
            bail!("目标电脑未在线，请开机后再发");
        }
        p.file_queue(&self.inner, peer, self.rt.handle()).send(command).map_err(|_| {
            tracing::warn!(?operation, peer = %peer.fmt_short(), "file_operation: queue stopped");
            anyhow!("file queue stopped")
        })
    }
}

struct Client {
    inner: Arc<Inner>,
    peer: EndpointId,
    connection: Mutex<Option<Connection>>,
}

#[derive(Debug)]
struct Transport;

impl std::fmt::Display for Transport {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str("file stream interrupted")
    }
}

async fn network<T, E: std::error::Error + Send + Sync + 'static>(
    op: impl Future<Output = Result<T, E>>,
) -> Result<T> {
    timeout(Duration::from_secs(60), op).await.context(Transport)?.context(Transport)
}

impl Client {
    fn new(inner: &Arc<Inner>, peer: EndpointId) -> Self {
        Self { inner: inner.clone(), peer, connection: Mutex::default() }
    }

    async fn open(&self, proof: &str, attempt: u8) -> Result<Connection> {
        use rc_net::net::DialResult;
        let mut cached = self.connection.lock().await;
        if let Some(c) = cached.as_ref().filter(|c| c.close_reason().is_none()) {
            return Ok(c.clone());
        }
        let endpoint = self.inner.endpoint.lock().unwrap().clone().context("network not ready")?;
        let allow_public = super::public_relays_enabled(&self.inner);
        let mut routes = own_map_urls(&self.inner);
        if attempt > 0 && allow_public {
            routes.extend(net_util::public_relays());
        }
        let (addrs, relays, lan) = {
            let peers = self.inner.peers.lock().unwrap();
            let p = peers.get(&self.peer).context("unknown file peer")?;
            let live = p.conn.as_ref().filter(|c| c.close_reason().is_none()).and_then(net_util::direct_addr);
            let addrs = net_util::merge_live_addrs(live, p.lan_addr(), &p.candidate_addrs());
            (addrs, p.dial_relays(&routes, allow_public), p.lan_addr())
        };
        rc_relay::tls::learn_all(&relays);
        let fallback = if relays.is_empty() { lan.as_slice() } else { &[] };
        let outcome = net_util::connect_with_fallback(
            &endpoint, self.peer, &addrs, &relays, fallback, FILES_ALPN, Duration::from_secs(15), || None,
        ).await;
        let conn = match outcome.result {
            DialResult::Connected(c) => c,
            DialResult::Failed(e) => {
                tracing::warn!(peer = %self.peer.fmt_short(), attempt, "file dial failed: {e}");
                return Err(anyhow!(e).context(Transport));
            }
            DialResult::TimedOut => {
                tracing::warn!(peer = %self.peer.fmt_short(), attempt, "file dial timed out");
                return Err(anyhow!("file connection timed out").context(Transport));
            }
        };
        ensure!(conn.remote_id() == self.peer, "file peer mismatch");
        net_util::send_file_identity(&conn, proof).await.inspect_err(|e| {
            tracing::warn!(peer = %self.peer.fmt_short(), attempt, "file identity send failed: {e}");
        }).context(Transport)?;
        *cached = Some(conn.clone());
        Ok(conn)
    }

    async fn reset_transport(&self, failed: &Connection) {
        let mut cached = self.connection.lock().await;
        if cached.as_ref().is_some_and(|c| c.stable_id() == failed.stable_id()) {
            *cached = None;
        }
    }

    async fn query(&self, request: Request) -> Result<Reply> {
        let proof = match &request {
            Request::PutText { .. } => "text:",
            Request::ListDir { .. } | Request::GetPath { .. } => "browse:",
            _ => "pending:",
        };
        for attempt in 0..=1u8 {
            let conn = self.open(proof, attempt).await?;
            let res = async {
                let mut stream = Stream::open(&conn, request.clone()).await?;
                stream.send.finish().context(Transport)?;
                stream.reply().await
            }.await;
            if res.as_ref().is_err_and(|e| e.is::<Transport>()) {
                self.reset_transport(&conn).await;
                if attempt == 0 {
                    continue;
                }
            }
            return res;
        }
        unreachable!()
    }
}

struct Stream {
    send: SendStream,
    recv: RecvStream,
}

impl Stream {
    async fn open(conn: &Connection, request: Request) -> Result<Self> {
        let (send, recv) = network(conn.open_bi()).await?;
        let mut stream = Stream { send, recv };
        stream.write(request.encode()?).await?;
        Ok(stream)
    }

    async fn write(&mut self, frame: Frame) -> Result<()> {
        network(self.send.write_all(&frame.encode()?)).await
    }

    async fn read(&mut self) -> Result<Frame> {
        let mut header = [0; 5];
        network(self.recv.read_exact(&mut header)).await?;
        let mut input = BytesMut::from(header.as_slice());
        if let Some(frame) = Frame::decode(&mut input)? { return Ok(frame); }
        let len = u32::from_be_bytes(header[..4].try_into().unwrap()) as usize;
        input.resize(4 + len, 0);
        network(self.recv.read_exact(&mut input[5..])).await?;
        Frame::decode(&mut input)?.context("incomplete file frame")
    }

    async fn reply(&mut self) -> Result<Reply> {
        match Reply::decode(self.read().await?)? {
            Reply::Error { code, message } => Err(anyhow!(message).context(RemoteFailure(code))),
            reply => Ok(reply),
        }
    }
}

struct Job {
    id: u128,
    state: &'static str,
    done_bytes: u64,
    total_bytes: u64,
    task: Option<Transfer>,
    cancel: Option<oneshot::Sender<()>>,
    output: Output,
    error: Option<String>,
}

#[derive(Default)]
pub(super) struct Output {
    files: Vec<(PathBuf, u128)>,
    texts: Vec<(u128, String)>,
    skipped: usize,
}

impl Job {
    fn new(id: u128, task: Transfer) -> Self {
        let total_bytes = match &task {
            Transfer::Pull(offers, Some(_)) => offers
                .iter()
                .filter(|o| o.kind == EntryKind::File)
                .fold(0u64, |n, o| n.saturating_add(o.len)),
            _ => 0,
        };
        Self {
            id,
            task: Some(task),
            state: "queued",
            done_bytes: 0,
            total_bytes,
            cancel: None,
            output: Output::default(),
            error: None,
        }
    }

    fn snapshot(&self) -> Value {
        let mut value = json!({
            "id":format!("{:032x}", self.id), "state":self.state,
            "doneBytes":self.done_bytes, "totalBytes":self.total_bytes,
            "paths":self.output.files.iter().map(|(p, _)| p).collect::<Vec<_>>(),
            "texts":self.output.texts.iter().map(|(id, text)| json!({
                "id":format!("{id:032x}"), "text":text,
            })).collect::<Vec<_>>(),
        });
        if let Some(e) = &self.error {
            value["error"] = json!(e);
        } else if self.output.skipped != 0 {
            value["error"] = json!(format!("Skipped {} inaccessible items", self.output.skipped));
        }
        value
    }
}

#[derive(Default)]
struct Inbox {
    batch: u128,
    offers: Vec<Offer>,
    deferred: Vec<Offer>,
    confirm: bool,
    pulling: Option<u128>,
    // The UI owns the body until the user chooses an action. Keep only offer → job for receipts.
    previewing: BTreeMap<u128, u128>,
    published: BTreeSet<u128>,
}

impl Inbox {
    fn show(&self, client: &Client) {
        let bytes = self.offers.iter().fold(0u64, |n, f| n.saturating_add(f.len));
        let mut texts = self.offers.iter().filter(|o| o.kind == EntryKind::Text);
        let files: Vec<_> = self.offers
            .iter()
            .filter(|o| o.kind == EntryKind::File)
            .map(|o| json!({ "name": o.name, "bytes": o.len }))
            .collect();
        let mut value = json!({
            "peer":client.peer.to_string(), "batch":format!("{:032x}", self.batch),
            "count":self.offers.len(), "bytes":bytes, "confirm":self.confirm,
            "textCount":texts.clone().count(),
            "files":files,
        });
        if let Some(first) = texts.next() {
            value["textPreview"] = json!(first.name);
        }
        client.inner.cb.on_file_pending(&value.to_string());
    }

    fn set(&mut self, client: &Client, offers: Vec<Offer>, confirm: bool) {
        if self.offers == offers && self.confirm == confirm { return; }
        self.batch = new_id();
        self.offers = offers;
        self.confirm = confirm;
        self.show(client);
    }

    // A published item is never offered again if its receipt was lost in transit.
    async fn check(&mut self, client: &Client) -> Result<()> {
        let (mut offers, confirm) = match client.query(Request::Pending).await? {
            Reply::Pending(v) => (v, false),
            Reply::Incoming(v) => (v, true),
            _ => bail!("invalid pending file response"),
        };
        self.published.retain(|id| offers.iter().any(|o| o.id == *id));
        offers.retain(|o| !self.published.contains(&o.id) && !self.previewing.contains_key(&o.id));
        let confirm = confirm || (offers.iter().any(|o| o.kind == EntryKind::Text)
            && !client.inner.peers.lock().unwrap().get(&client.peer).is_some_and(|p| p.remembered));
        self.set(client, offers, confirm);
        self.ack(client).await
    }

    async fn ack(&mut self, client: &Client) -> Result<()> {
        while let Some(&id) = self.published.first() {
            ensure!(client.query(Request::Ack { id }).await? == Reply::Done, "file receipt not confirmed");
            self.published.remove(&id);
        }
        Ok(())
    }
}

async fn queue(
    client: Arc<Client>, sender: mpsc::WeakUnboundedSender<Command>,
    mut rx: mpsc::UnboundedReceiver<Command>,
) {
    let browse = Arc::new(Client::new(&client.inner, client.peer));
    let mut jobs: VecDeque<Job> = VecDeque::new();
    let mut inbox = Inbox::default();
    let mut stopped = None;
    while let Some(command) = rx.recv().await {
        let Some(tx) = sender.upgrade().filter(|_| !matches!(command, Command::Stop)) else {
            rx.close();
            stopped = Some(command);
            break;
        };
        let by_id = |id| jobs.iter().position(|j| j.id == id);
        match command {
            Command::ListDir { req_id, path, show_hidden } => {
                let browse = browse.clone();
                tokio::spawn(async move {
                    let payload = match browse.query(Request::ListDir { path: path.clone(), show_hidden }).await {
                        Ok(Reply::DirList { path, parent, roots, entries, truncated }) => json!({
                            "peer": browse.peer.to_string(),
                            "reqId": req_id,
                            "ok": true,
                            "path": path,
                            "parent": parent,
                            "truncated": truncated,
                            "roots": roots.into_iter().map(|r| json!({
                                "key": r.key,
                                "label": r.label,
                                "path": r.path,
                            })).collect::<Vec<_>>(),
                            "entries": entries.into_iter().map(|e| json!({
                                "name": e.name,
                                "path": e.path,
                                "isDir": e.kind == EntryKind::Directory,
                                "len": e.len,
                                "modifiedMs": e.modified_ms,
                            })).collect::<Vec<_>>(),
                        }),
                        Ok(_) => json!({
                            "peer": browse.peer.to_string(),
                            "reqId": req_id,
                            "ok": false,
                            "path": path,
                            "error": "目录响应格式异常",
                        }),
                        Err(e) => json!({
                            "peer": browse.peer.to_string(),
                            "reqId": req_id,
                            "ok": false,
                            "path": path,
                            "error": format!("{}", e.root_cause()),
                        }),
                    };
                    browse.inner.cb.on_remote_dir(&payload.to_string());
                });
                continue;
            }
            Command::PullRemote(id, items, dest) => {
                jobs.push_back(Job::new(id, Transfer::PullRemote(items, dest)));
            }
            Command::Check(available) => {
                if !available {
                    inbox.set(&client, Vec::new(), false);
                } else if inbox.pulling.is_none() && let Err(e) = inbox.check(&client).await {
                    tracing::warn!("pending files: {e:#}");
                }
                continue;
            }
            Command::Decline(batch) => {
                if inbox.batch != batch { continue; }
                let ids: Vec<_> = inbox.offers.iter().map(|o| o.id).collect();
                inbox.set(&client, Vec::new(), false);
                for id in ids {
                    if let Err(e) = client.query(Request::Decline { id }).await {
                        tracing::warn!("decline transfer: {e:#}");
                        break;
                    }
                }
                continue;
            }
            Command::Accept(id, paths, texts) => {
                let mut received = false;
                for offer in &texts {
                    if inbox.previewing.get(offer) == Some(&id) {
                        inbox.previewing.remove(offer);
                        inbox.published.insert(*offer);
                        received = true;
                    }
                }
                if (texts.is_empty() || !paths.is_empty()) && inbox.pulling == Some(id)
                    && let Some(n) = by_id(id)
                    && jobs[n].cancel.is_none() && jobs[n].task.is_none()
                {
                    inbox.pulling = None;
                    for (path, offer) in jobs.remove(n).unwrap().output.files {
                        if paths.contains(&path) { inbox.published.insert(offer); }
                    }
                    received = true;
                }
                if !received { continue; }
                if let Err(e) = inbox.ack(&client).await {
                    tracing::warn!("receipt pending until next contact: {e:#}");
                }
                let _ = tx.send(Command::Check(true));
                continue;
            }
            Command::Send(id, paths) => {
                jobs.push_back(Job::new(id, Transfer::Send(paths)));
            }
            Command::SendText(id, text) => jobs.push_back(Job::new(id, Transfer::Text(text))),
            Command::Pull(id, batch, dest) => {
                if inbox.batch != batch || !inbox.offers.iter().any(|o| dest.is_some() || o.kind == EntryKind::Text) {
                    client.inner.cb.on_file_transfers_updated(&json!({
                        "peer":client.peer.to_string(), "jobs":[{"id":format!("{id:032x}"),"state":"failed","error":"文件已失效"}],
                    }).to_string());
                    continue;
                }
                // A preview fetch must never accept or stage files from a mixed batch;
                // stash non-text offers so they are restored if the preview pull fails.
                let offers = if dest.is_none() {
                    let (text, rest): (Vec<_>, Vec<_>) = std::mem::take(&mut inbox.offers)
                        .into_iter()
                        .partition(|o| o.kind == EntryKind::Text);
                    inbox.deferred = rest;
                    text
                } else {
                    inbox.deferred.clear();
                    std::mem::take(&mut inbox.offers)
                };
                inbox.pulling = Some(id);
                inbox.show(&client);
                jobs.push_back(Job::new(id, Transfer::Pull(offers, dest)));
            }
            Command::Progress { id, done_bytes, total_bytes } => {
                if let Some(n) = by_id(id) && jobs[n].state == "running" {
                    let j = &mut jobs[n];
                    let next_done = done_bytes.max(j.done_bytes);
                    let next_total = total_bytes.max(j.total_bytes).max(next_done);
                    if next_done != j.done_bytes || next_total != j.total_bytes {
                        j.done_bytes = next_done;
                        j.total_bytes = next_total;
                        let snapshots: Vec<_> = jobs.iter().map(Job::snapshot).collect();
                        client.inner.cb.on_file_transfers_updated(&json!({
                            "peer":client.peer.to_string(), "jobs":snapshots
                        }).to_string());
                    }
                }
                continue;
            }
            Command::Finished { id, result, output, preview_only } => {
                let Some(n) = by_id(id) else { continue };
                let j = &mut jobs[n];
                j.cancel = None;
                inbox.previewing.extend(output.texts.iter().map(|(offer, _)| (*offer, id)));
                if inbox.pulling == Some(id) && output.files.is_empty() {
                    inbox.pulling = None;
                    let deferred = std::mem::take(&mut inbox.deferred);
                    // Never turn a bad auto-fetched preview into a tight request loop.
                    if !preview_only || matches!(result, Some(Ok(()))) {
                        let _ = tx.send(Command::Check(true));
                    } else if !deferred.is_empty() {
                        inbox.set(&client, deferred, inbox.confirm);
                    }
                }
                j.output = output;
                match result {
                    Some(Ok(())) => {
                        j.state = "completed";
                        if j.total_bytes > 0 {
                            j.done_bytes = j.total_bytes;
                        }
                    }
                    Some(Err(e)) => {
                        tracing::warn!(peer = %client.peer.fmt_short(), "file transfer {id:032x} failed: {e}");
                        j.state = "failed";
                        j.error = Some(format!("{e:#}"));
                    }
                    None => j.state = "canceled",
                }
            }
            Command::Refresh => inbox.show(&client),
            Command::Stop => unreachable!(),
        }
        let running = jobs.iter().filter(|j| j.state == "running").count();
        for j in jobs.iter_mut().filter(|j| j.task.is_some()).take(2 - running) {
            let task = j.task.take().unwrap();
            let (stop, mut cancel) = oneshot::channel();
            j.state = "running";
            j.cancel = Some(stop);
            // Each upload has its own approval; the inbox connection never authorizes a push.
            let target = match &task {
                Transfer::Send(_) | Transfer::Text(_) => Arc::new(Client::new(&client.inner, client.peer)),
                Transfer::PullRemote(..) => browse.clone(),
                Transfer::Pull(..) => client.clone(),
            };
            // A running job must not keep the queue alive after the peer is forgotten.
            let finished = sender.clone();
            let mut work = Work::new(j.id, target, Some(sender.clone()));
            tokio::spawn(async move {
                let preview_only = matches!(task, Transfer::Pull(_, None));
                let mut output = Output::default();
                let result = tokio::select! {
                    biased;
                    _ = &mut cancel => None,
                    result = work.run(task, &mut output) => Some(result),
                };
                // Cancel only over the authorized connection; never redial or prompt after refusal.
                if let Some(id) = work.active {
                    let connection = work.client.connection.lock().await.clone();
                    if let Some(c) = connection.filter(|c| c.close_reason().is_none()) {
                        let _ = timeout(Duration::from_secs(2), async {
                            let mut stream = Stream::open(&c, Request::Cancel { id }).await?;
                            stream.reply().await
                        }).await;
                    }
                }
                if let Some(tx) = finished.upgrade() {
                    let _ = tx.send(Command::Finished { id: work.id, result, output, preview_only });
                }
            });
        }
        let snapshots: Vec<_> = jobs.iter().map(Job::snapshot).collect();
        client.inner.cb.on_file_transfers_updated(&json!({
            "peer":client.peer.to_string(), "jobs":snapshots
        }).to_string());
        jobs.retain_mut(|j| {
            j.output.texts.clear();
            j.task.is_some() || j.cancel.is_some() || inbox.pulling == Some(j.id)
        });
    }
    inbox.set(&client, Vec::new(), false);
    let mut canceled = BTreeSet::new();
    for j in jobs {
        if j.cancel.is_some() || j.task.is_some() { canceled.insert(j.id); }
    }
    // The UI owns staging files as soon as enqueue succeeds, before a Job exists.
    while let Some(command) = stopped {
        match command {
            Command::Send(id, _) | Command::SendText(id, _) | Command::Pull(id, _, _) | Command::PullRemote(id, _, _) => { canceled.insert(id); }
            _ => {}
        }
        stopped = rx.try_recv().ok();
    }
    if !canceled.is_empty() {
        client.inner.cb.on_file_transfers_updated(&json!({
            "peer": client.peer.to_string(),
            "jobs": canceled.iter().map(|id| json!({"id": format!("{id:032x}"), "state": "canceled"})).collect::<Vec<_>>()
        }).to_string());
    }
}

struct ProgressTracker {
    id: u128,
    tx: Option<mpsc::WeakUnboundedSender<Command>>,
    completed_bytes: u64,
    total_bytes: u64,
    last_emit: Option<std::time::Instant>,
}

impl ProgressTracker {
    fn emit(&mut self, item_pos: u64, force: bool) {
        let Some(weak) = &self.tx else { return };
        let now = std::time::Instant::now();
        if !force && self.last_emit.is_some_and(|t| now.duration_since(t) < Duration::from_millis(45)) {
            return;
        }
        if let Some(tx) = weak.upgrade() {
            self.last_emit = Some(now);
            let done = self.completed_bytes.saturating_add(item_pos);
            let total = self.total_bytes.max(done);
            let _ = tx.send(Command::Progress { id: self.id, done_bytes: done, total_bytes: total });
        }
    }
}

struct Work {
    id: u128,
    client: Arc<Client>,
    active: Option<u128>,
    progress: ProgressTracker,
}

impl Work {
    fn new(id: u128, client: Arc<Client>, tx: Option<mpsc::WeakUnboundedSender<Command>>) -> Self {
        Self {
            id,
            client,
            active: None,
            progress: ProgressTracker {
                id,
                tx,
                completed_bytes: 0,
                total_bytes: 0,
                last_emit: None,
            },
        }
    }
}

struct Item {
    local: PathBuf,
    remote: FilePath,
    remote_host_path: Option<String>,
    offer: Option<u128>,
    directory: bool,
    len: u64,
    modified_ms: i64,
}

fn child(dir: &FilePath, name: &str) -> Result<FilePath> {
    ensure!(path_parts(name)?.count() == 1, "invalid file name");
    let relative = if dir.relative.is_empty() { name.into() } else { format!("{}/{name}", dir.relative) };
    Ok(FilePath { relative })
}

fn identity(meta: &std::fs::Metadata) -> Result<(u64, i64)> {
    let time = meta.modified()?.duration_since(UNIX_EPOCH)?.as_millis() as i64;
    Ok((if meta.is_file() { meta.len() } else { 0 }, time))
}

async fn uploads(inputs: Vec<PathBuf>, dir: FilePath, out: &mut Output) -> Result<Vec<Item>> {
    let mut pending: VecDeque<_> = inputs.into_iter().map(|path| (path, dir.clone())).collect();
    let mut items = Vec::new();
    while let Some((local, parent)) = pending.pop_front() {
        let meta = match fs::symlink_metadata(&local).await {
            Ok(m) if m.is_file() || m.is_dir() => m,
            Ok(_) => { out.skipped += 1; continue; }
            Err(e) if e.kind() == ErrorKind::PermissionDenied => { out.skipped += 1; continue; }
            Err(e) => return Err(e.into()),
        };
        let remote = child(&parent, local.file_name().and_then(|s| s.to_str()).context("invalid source name")?)?;
        let (len, modified_ms) = identity(&meta)?;
        if meta.is_dir() {
            let mut list = match fs::read_dir(&local).await {
                Ok(dir) => dir,
                Err(e) if e.kind() == ErrorKind::PermissionDenied => { out.skipped += 1; continue; }
                Err(e) => return Err(e.into()),
            };
            while let Some(entry) = list.next_entry().await? {
                pending.push_back((entry.path(), remote.clone()));
            }
        }
        items.push(Item { local, remote, remote_host_path: None, offer: None, directory: meta.is_dir(), len, modified_ms });
    }
    Ok(items)
}

#[derive(Debug)]
struct RemoteFailure(u16);

impl std::fmt::Display for RemoteFailure {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "file request failed ({})", self.0)
    }
}

fn denied(err: &anyhow::Error) -> bool {
    err.downcast_ref::<std::io::Error>().is_some_and(|e| e.kind() == ErrorKind::PermissionDenied)
}

fn check_space(dir: &Path, total: u64) -> Result<()> {
    #[cfg(any(target_os = "android", target_os = "ios"))]
    {
        use std::{ffi::CString, mem::MaybeUninit, os::unix::ffi::OsStrExt};
        let path = CString::new(dir.as_os_str().as_bytes())?;
        let mut stats = MaybeUninit::<libc::statvfs>::uninit();
        if unsafe { libc::statvfs(path.as_ptr(), stats.as_mut_ptr()) } != 0 {
            return Err(std::io::Error::last_os_error().into());
        }
        let stats = unsafe { stats.assume_init() };
        let free = (stats.f_bavail as u64).saturating_mul(stats.f_frsize as u64);
        ensure!(free >= total, "not enough free space locally");
    }
    #[cfg(not(any(target_os = "android", target_os = "ios")))]
    let _ = (dir, total);
    Ok(())
}

fn check_parent(path: &Path) -> Result<()> {
    let parent = path.parent().context("missing file parent")?;
    ensure!(parent.canonicalize()? == parent, "unsafe destination directory");
    Ok(())
}

struct Part(PathBuf);

impl Drop for Part {
    fn drop(&mut self) {
        if let Err(e) = std::fs::remove_file(&self.0)
            && e.kind() != ErrorKind::NotFound
        {
            tracing::warn!("could not remove transfer partial: {e}");
        }
    }
}

impl Part {
    fn publish(&self, path: &Path, id: u128, out: &mut Output) -> Result<()> {
        check_parent(path)?;
        let stem = path.file_stem().and_then(|s| s.to_str()).context("invalid file name")?;
        let ext = path.extension().map(|ext| format!(".{}", ext.to_string_lossy())).unwrap_or_default();
        let mut candidate = path.to_owned();
        for n in 1..=10_000 {
            // Android app sandboxes deny hard links; publish without overwriting on every platform.
            #[cfg(target_os = "android")]
            let published = {
                use std::{ffi::CString, os::unix::ffi::OsStrExt};
                let from = CString::new(self.0.as_os_str().as_bytes())?;
                let to = CString::new(candidate.as_os_str().as_bytes())?;
                let result = unsafe {
                    libc::syscall(libc::SYS_renameat2, libc::AT_FDCWD, from.as_ptr(),
                        libc::AT_FDCWD, to.as_ptr(), libc::RENAME_NOREPLACE)
                };
                if result == 0 { Ok(()) } else { Err(std::io::Error::last_os_error()) }
            };
            #[cfg(not(target_os = "android"))]
            let published = std::fs::hard_link(&self.0, &candidate);
            match published {
                Ok(()) => {
                    out.files.push((candidate, id));
                    return Ok(());
                }
                Err(e) if e.kind() == ErrorKind::AlreadyExists => {
                    candidate = path.with_file_name(format!("{stem} ({n}){ext}"));
                }
                Err(e) => return Err(e.into()),
            }
        }
        bail!("too many file name collisions")
    }
}

fn terminal_close(err: &ConnectionError) -> bool {
    // TLS alert 120: no_application_protocol.
    let no_alpn = iroh::endpoint::TransportErrorCode::crypto(120);
    match err {
        ConnectionError::ApplicationClosed(c) =>
            c.error_code.into_inner() != u64::from(rc_proto::proto::CLOSE_DISCONNECTED),
        ConnectionError::TransportError(e) => e.code == no_alpn,
        ConnectionError::ConnectionClosed(c) => c.error_code == no_alpn,
        _ => false,
    }
}

impl Work {
    async fn run(&mut self, task: Transfer, out: &mut Output) -> Result<()> {
        let items = match task {
            Transfer::Send(paths) => {
                uploads(paths, FilePath { relative: String::new() }, out).await?
            }
            Transfer::Text(text) => {
                let reply = self.client.query(Request::PutText { id: self.id, text }).await?;
                ensure!(reply == Reply::Done, "text not accepted");
                return Ok(());
            }
            Transfer::Pull(offers, dest) => {
                let (texts, files): (Vec<_>, Vec<_>) = offers.into_iter().partition(|o| o.kind == EntryKind::Text);
                for offer in texts {
                    let Reply::Text(text) = self.client.query(Request::GetInit { id: offer.id, offset: 0 }).await?
                        else { bail!("text not available") };
                    ensure!(text.len() as u64 == offer.len && text.starts_with(&offer.name), "text source changed");
                    out.texts.push((offer.id, text));
                }
                if files.is_empty() { return Ok(()); }
                ensure!(files.iter().all(|o| o.kind == EntryKind::File), "unsupported pending directory");
                let dest = dest.context("missing destination")?;
                fs::create_dir_all(&dest).await?;
                let dir = fs::canonicalize(&dest).await?;
                let total = files.iter().try_fold(0u64, |n, o| n.checked_add(o.len)).context("transfer too large")?;
                check_space(&dir, total)?;
                files.into_iter().map(|offer| Item {
                    local: dir.join(&offer.name),
                    remote: FilePath { relative: offer.name },
                    remote_host_path: None,
                    offer: Some(offer.id), directory: false, len: offer.len, modified_ms: offer.modified_ms,
                }).collect()
            }
            Transfer::PullRemote(remote_items, dest) => {
                fs::create_dir_all(&dest).await?;
                let dir = fs::canonicalize(&dest).await?;
                remote_items.into_iter().map(|entry| Item {
                    local: dir.join(&entry.name),
                    remote: FilePath { relative: entry.name },
                    remote_host_path: Some(entry.path),
                    offer: None,
                    directory: false,
                    len: 0,
                    modified_ms: 0,
                }).collect()
            }
        };
        self.progress.completed_bytes = 0;
        self.progress.total_bytes = items.iter().fold(0u64, |n, it| n.saturating_add(it.len));
        let mut completed = 0;
        let mut expired = false;
        for item in items {
            match self.copy(item, out).await {
                Ok(transferred_len) => {
                    self.progress.completed_bytes = self.progress.completed_bytes.saturating_add(transferred_len);
                    completed += 1;
                }
                Err(e) if matches!(e.downcast_ref::<RemoteFailure>(), Some(RemoteFailure(410))) => expired = true,
                Err(e) if denied(&e) => out.skipped += 1,
                Err(e) => return Err(e),
            }
            self.active = None;
        }
        ensure!(!expired, "文件已失效");
        ensure!(completed > 0, "no accessible files");
        Ok(())
    }

    async fn copy(&mut self, item: Item, out: &mut Output) -> Result<u64> {
        let mut id = item.offer.unwrap_or_else(new_id);
        let is_download = item.offer.is_some() || item.remote_host_path.is_some();
        let mut partial = None;
        if is_download {
            check_parent(&item.local)?;
            ensure!(!item.remote.relative.to_ascii_lowercase().ends_with(".rcpart"), "reserved file name");
            let path = item.local.with_file_name(format!(".{:032x}.rcpart", new_id()));
            let file = std::fs::File::create_new(&path)?;
            partial = Some((Part(path), fs::File::from_std(file)));
        }
        let proof = if item.remote_host_path.is_some() {
            "browse:"
        } else if item.offer.is_some() {
            "pending:"
        } else {
            ""
        };
        let mut expected_remote: Option<(u64, i64)> = None;
        let mut attempt = 0;
        loop {
            self.active = (!is_download).then_some(id);
            let mut connection = None;
            let result = async {
                let conn = connection.insert(self.client.open(proof, attempt).await?);
                if let (Some(host_path), Some((part, file))) = (&item.remote_host_path, &mut partial) {
                    Self::download_remote_path(conn, id, host_path, &item, &mut expected_remote, part, file, out, &mut self.progress).await
                } else if let Some((part, file)) = &mut partial {
                    Self::download(conn, id, &item, part, file, out, &mut self.progress).await
                } else {
                    Self::upload(conn, id, &item, &mut self.progress).await
                }
            }.await;
            match result {
                Ok(done_len) => return Ok(done_len),
                Err(e) if e.is::<Transport>() => {
                    if let Some(conn) = &connection {
                        self.client.reset_transport(conn).await;
                    }
                    let closed = connection.as_ref().and_then(Connection::close_reason);
                    let retry = attempt < 3 && !closed.as_ref().is_some_and(terminal_close)
                        && !e.chain().filter_map(|cause| cause.downcast_ref::<ConnectionError>()).any(terminal_close);
                    tracing::warn!(peer = %self.client.peer.fmt_short(), attempt, retry, "file copy: {}", e.root_cause());
                    if !retry { return Err(e); }
                    tokio::time::sleep(Duration::from_secs(1 << attempt)).await;
                }
                Err(e) if matches!(e.downcast_ref::<RemoteFailure>(), Some(RemoteFailure(412))) && attempt == 0 => {
                    if is_download { return Err(e); }
                    id = new_id();
                }
                Err(e) => return Err(e),
            }
            attempt += 1;
        }
    }

    async fn upload(conn: &Connection, id: u128, item: &Item, progress: &mut ProgressTracker) -> Result<u64> {
        let mut stream = Stream::open(conn, Request::PutInit {
            id, file: item.remote.clone(), len: item.len,
            modified_ms: item.modified_ms,
            kind: if item.directory { EntryKind::Directory } else { EntryKind::File },
        }).await?;
        let Reply::Ready { len, resume_offset, .. } = stream.reply().await?
            else { bail!("upload not accepted") };
        ensure!(len == item.len, "upload length mismatch");
        if !item.directory {
            ensure!(fs::symlink_metadata(&item.local).await?.is_file(), "source is no longer a regular file");
            let mut file = fs::File::open(&item.local).await?;
            let expected = (item.len, item.modified_ms);
            ensure!(identity(&file.metadata().await?)? == expected, "source changed");
            file.seek(std::io::SeekFrom::Start(resume_offset)).await?;
            let mut offset = resume_offset;
            if offset > 0 {
                progress.emit(offset, false);
            }
            let mut buf = vec![0u8; MAX_CHUNK];
            while offset < len {
                let n = file.read(&mut buf[..(len - offset).min(MAX_CHUNK as u64) as usize]).await?;
                ensure!(n > 0, "source truncated");
                stream.write(Frame { kind: Kind::Data, payload: Bytes::copy_from_slice(&buf[..n]) }).await?;
                offset += n as u64;
                progress.emit(offset, false);
            }
            ensure!(identity(&file.metadata().await?)? == expected, "source changed during upload");
        }
        stream.write(Frame { kind: Kind::Finish, payload: Bytes::new() }).await?;
        stream.send.finish().context(Transport)?;
        let Reply::Stored { .. } = stream.reply().await? else { bail!("upload not confirmed") };
        progress.emit(len, true);
        Ok(len)
    }

    async fn download(
        conn: &Connection, id: u128, item: &Item, part: &Part, file: &mut fs::File, out: &mut Output,
        progress: &mut ProgressTracker,
    ) -> Result<u64> {
        let offset = file.stream_position().await?;
        let mut stream = Stream::open(conn, Request::GetInit { id, offset }).await?;
        let Reply::Ready { len, modified_ms, resume_offset } = stream.reply().await?
            else { bail!("download not accepted") };
        ensure!((len, modified_ms, resume_offset) == (item.len, item.modified_ms, offset), "download source changed");
        let mut pos = offset;
        if pos > 0 {
            progress.emit(pos, false);
        }
        loop {
            let frame = stream.read().await?;
            match frame.kind {
                Kind::Data => {
                    let n = frame.payload.len() as u64;
                    ensure!(n > 0 && n <= len - pos, "invalid file chunk");
                    file.write_all(&frame.payload).await?;
                    pos += n;
                    progress.emit(pos, false);
                }
                Kind::Finish if frame.payload.is_empty() && pos == len => break,
                Kind::Error => {
                    if let Reply::Error { code, message } = Reply::decode(frame)? {
                        return Err(anyhow!(message).context(RemoteFailure(code)));
                    }
                    bail!("invalid error frame");
                }
                _ => bail!("incomplete download"),
            }
        }
        progress.emit(len, true);
        file.flush().await?;
        file.sync_data().await?;
        part.publish(&item.local, id, out)?;
        Ok(len)
    }

    async fn download_remote_path(
        conn: &Connection,
        id: u128,
        host_path: &str,
        item: &Item,
        expected_remote: &mut Option<(u64, i64)>,
        part: &Part,
        file: &mut fs::File,
        out: &mut Output,
        progress: &mut ProgressTracker,
    ) -> Result<u64> {
        let offset = file.stream_position().await?;
        let mut stream = Stream::open(conn, Request::GetPath {
            path: host_path.to_owned(),
            offset,
        }).await?;
        let Reply::Ready { len, modified_ms, resume_offset } = stream.reply().await?
            else { bail!("download not accepted") };
        ensure!(resume_offset == offset && offset <= len, "download offset mismatch");
        if let Some((exp_len, exp_mod)) = *expected_remote {
            ensure!((len, modified_ms) == (exp_len, exp_mod), "download source changed");
        } else {
            if let Some(parent) = item.local.parent() {
                check_space(parent, len.saturating_sub(offset))?;
            }
            *expected_remote = Some((len, modified_ms));
            let needed_total = progress.completed_bytes.saturating_add(len);
            if progress.total_bytes < needed_total {
                progress.total_bytes = needed_total;
            }
        }
        let mut pos = offset;
        if pos > 0 {
            progress.emit(pos, false);
        }
        loop {
            let frame = stream.read().await?;
            match frame.kind {
                Kind::Data => {
                    let n = frame.payload.len() as u64;
                    ensure!(n > 0 && n <= len - pos, "invalid file chunk");
                    file.write_all(&frame.payload).await?;
                    pos += n;
                    progress.emit(pos, false);
                }
                Kind::Finish if frame.payload.is_empty() && pos == len => break,
                Kind::Error => {
                    if let Reply::Error { code, message } = Reply::decode(frame)? {
                        return Err(anyhow!(message).context(RemoteFailure(code)));
                    }
                    bail!("invalid error frame");
                }
                _ => bail!("incomplete download"),
            }
        }
        progress.emit(len, true);
        file.flush().await?;
        file.sync_data().await?;
        part.publish(&item.local, id, out)?;
        Ok(len)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use iroh::{Endpoint, EndpointAddr, RelayMode, endpoint::presets::Minimal};

    #[test]
    fn transfer_retries_disconnect_but_not_a_refusal_or_unsupported_alpn() {
        use rc_proto::proto::{CLOSE_DENIED, CLOSE_DISCONNECTED, CLOSE_LOCKED, CLOSE_NOT_MET, CLOSE_STOPPED};
        for code in [CLOSE_DENIED, CLOSE_LOCKED, CLOSE_NOT_MET, CLOSE_STOPPED, CLOSE_DISCONNECTED] {
            let close = iroh::endpoint::ApplicationClose { error_code: code.into(), reason: Default::default() };
            assert_eq!(terminal_close(&ConnectionError::ApplicationClosed(close)), code != CLOSE_DISCONNECTED);
        }
        let alpn = iroh::endpoint::TransportError::new(
            iroh::endpoint::TransportErrorCode::crypto(120), "no_application_protocol".into(),
        );
        assert!(terminal_close(&ConnectionError::TransportError(alpn)));
    }

    #[test]
    fn offline_send_does_not_start_or_queue_transfer() -> Result<()> {
        let dir = std::env::temp_dir().join(format!("rc-file-offline-{:032x}", new_id()));
        let inner = super::super::keep_tests::offline_inner(&dir);
        let id = SecretKey::generate().public();
        let mut p = PeerState::new();
        p.file_peer_offline();
        inner.peers.lock().unwrap().insert(id, p);
        let eng = Engine { rt: tokio::runtime::Builder::new_current_thread().enable_all().build()?, inner };
        let payload = json!({"peer":id.to_string(), "id":format!("{:032x}", new_id()),
            "sources":[dir.join("example.txt")]}).to_string();
        assert!(eng.file_operation(Operation::SendFiles, &payload).unwrap_err().to_string().contains("目标电脑未在线"));
        let message = |text: &str| json!({"peer":id.to_string(), "id":format!("{:032x}", new_id()), "text":text}).to_string();
        assert!(eng.file_operation(Operation::SendText, &message("你好")).unwrap_err().to_string().contains("目标电脑未在线"));
        let too_long = "字".repeat(rc_proto::files::MAX_TEXT / 3 + 1);
        assert!(eng.file_operation(Operation::SendText, &message(&too_long)).unwrap_err().to_string().contains("64 KiB"));
        assert!(eng.inner.peers.lock().unwrap()[&id].files.is_none());
        drop(eng);
        std::fs::remove_dir_all(dir)?;
        Ok(())
    }

    async fn until(
        events: &mut mpsc::UnboundedReceiver<(&'static str, String)>,
        kind: &str,
        matches: impl Fn(&Value) -> bool,
    ) -> Value {
        while let Some((tag, json)) = events.recv().await {
            let value = serde_json::from_str(&json).unwrap();
            if tag == kind && matches(&value) { return value; }
        }
        panic!("missing {kind} callback")
    }

    #[tokio::test]
    async fn stopping_queue_cancels_running_and_unregistered_ids_once() -> Result<()> {
        for explicit_stop in [false, true] {
            let dir = std::env::temp_dir().join(format!("rc-file-stop-{:032x}", new_id()));
            let (events, mut observed) = mpsc::unbounded_channel();
            let inner = super::super::keep_tests::offline_inner_with_file_events(&dir, Some(events));
            let client = Arc::new(Client::new(&inner, SecretKey::generate().public()));
            let (tx, rx) = mpsc::unbounded_channel();
            let mut worker = std::pin::pin!(queue(client, tx.downgrade(), rx));
            tx.send(Command::SendText(1, "in flight".into())).unwrap();
            tokio::select! {
                biased;
                _ = &mut worker => panic!("queue stopped early"),
                _ = until(&mut observed, "jobs", |v| v["jobs"][0]["state"] == "running") => {}
            }
            if explicit_stop { tx.send(Command::Stop).unwrap(); }
            tx.send(Command::Send(2, vec![dir.join("queued")])).unwrap();
            tx.send(Command::Pull(3, 0, None)).unwrap();
            tx.send(Command::SendText(4, "queued".into())).unwrap();
            if !explicit_stop { drop(tx); }
            worker.await;
            let (tag, payload) = observed.try_recv()?;
            assert_eq!(tag, "jobs");
            let value: Value = serde_json::from_str(&payload)?;
            let jobs = value["jobs"].as_array().unwrap();
            assert!(jobs.iter().all(|job| job["state"] == "canceled"));
            assert_eq!(jobs.iter().map(|j| hex_id(&j["id"])).collect::<Result<Vec<_>>>()?, [1, 2, 3, 4]);
            assert!(observed.try_recv().is_err());
            fs::remove_dir_all(dir).await?;
        }
        Ok(())
    }

    #[tokio::test]
    async fn mobile_text_is_memory_only_and_receipts_follow_each_action() -> Result<()> {
        let dir = std::env::temp_dir().join(format!("rc-text-{:032x}", new_id()));
        let (events, mut observed) = mpsc::unbounded_channel();
        let inner = super::super::keep_tests::offline_inner_with_file_events(&dir, Some(events));
        let server = Endpoint::builder(Minimal).relay_mode(RelayMode::Disabled)
            .alpns(vec![FILES_ALPN.to_vec()]).bind().await?;
        let mobile = Endpoint::builder(Minimal).relay_mode(RelayMode::Disabled).bind().await?;
        let port = server.bound_sockets().into_iter().find(|a| a.is_ipv4()).unwrap().port();
        let mut state = PeerState::new();
        state.lan = Some((([127, 0, 0, 1], port).into(), std::time::Instant::now()));
        inner.peers.lock().unwrap().insert(server.id(), state);
        *inner.endpoint.lock().unwrap() = Some(mobile.clone());
        let client = Arc::new(Client::new(&inner, server.id()));
        let (tx, rx) = mpsc::unbounded_channel();
        let work = tokio::spawn(queue(client, tx.downgrade(), rx));
        let link = "https://example.org/你好";
        let body = "普通文字\n第二行";
        let peer = async {
            let push = server.accept().await.unwrap().await?;
            assert_eq!(rc_net::net::read_file_identity(&push).await?, "text:");
            let (send, recv) = push.accept_bi().await?;
            let mut s = Stream { send, recv };
            assert_eq!(Request::decode(s.read().await?)?, Request::PutText { id: 73, text: body.into() });
            s.write(Reply::Done.encode()?).await?;
            s.send.finish()?;
            let pull = server.accept().await.unwrap().await?;
            assert_eq!(rc_net::net::read_file_identity(&pull).await?, "pending:");
            let mut offers = vec![
                Offer { id: 8, name: "untouched.bin".into(), kind: EntryKind::File, len: 7, modified_ms: 0 },
                Offer { id: 9, name: link.into(), kind: EntryKind::Text, len: link.len() as u64, modified_ms: 0 },
                Offer { id: 10, name: "普通".into(), kind: EntryKind::Text, len: body.len() as u64, modified_ms: 0 },
            ];
            let mut acks = Vec::new();
            let mut receipts_checked = 0;
            loop {
                let (send, recv) = pull.accept_bi().await?;
                let mut s = Stream { send, recv };
                let reply = match Request::decode(s.read().await?)? {
                    Request::Pending => Reply::Pending(offers.clone()),
                    Request::GetInit { id: 9, offset: 0 } => Reply::Text(link.into()),
                    Request::GetInit { id: 10, offset: 0 } => Reply::Text(body.into()),
                    Request::Ack { id } => {
                        acks.push(id);
                        offers.retain(|o| o.id != id);
                        Reply::Done
                    }
                    other => panic!("unexpected request {other:?}"),
                };
                s.write(reply.encode()?).await?;
                s.send.finish()?;
                if !acks.is_empty() && matches!(reply, Reply::Pending(_)) {
                    receipts_checked += 1;
                    if receipts_checked == 2 { break; }
                }
            }
            assert_eq!(acks, [10, 9]);
            assert_eq!(offers[0].id, 8);
            Ok::<_, anyhow::Error>(())
        };
        let run = async {
            tx.send(Command::SendText(73, body.into())).unwrap();
            until(&mut observed, "jobs", |v| v["jobs"][0]["state"] == "completed").await;
            tx.send(Command::Check(true)).unwrap();
            until(&mut observed, "pending", |v| v["count"] == 3 && v["confirm"] == true).await;
            inner.peers.lock().unwrap().get_mut(&server.id()).unwrap().remembered = true;
            tx.send(Command::Check(true)).unwrap();
            let p = until(&mut observed, "pending", |v| v["count"] == 3 && v["confirm"] == false).await;
            assert_eq!(p["textCount"], 2);
            assert_eq!(p["textPreview"], link);
            tx.send(Command::Pull(74, hex_id(&p["batch"])?, None)).unwrap();
            let v = until(&mut observed, "jobs", |v| v["jobs"][0]["state"] == "completed").await;
            let job = &v["jobs"][0];
            assert_eq!(job["paths"], json!([]));
            assert_eq!(job["texts"][0]["text"], link);
            assert_eq!(job["texts"][1]["text"], body);
            assert_eq!(hex_id(&job["texts"][1]["id"])?, 10);
            until(&mut observed, "pending", |v| v["count"] == 1 && v["textCount"] == 0).await;
            tx.send(Command::Accept(73, vec![], vec![9])).unwrap();
            tx.send(Command::Accept(74, vec![], vec![8, 10])).unwrap();
            tx.send(Command::Accept(74, vec![], vec![10, 9])).unwrap();
            Ok::<_, anyhow::Error>(())
        };
        timeout(Duration::from_secs(10), async { tokio::try_join!(peer, run) }).await??;
        tx.send(Command::Stop).unwrap();
        work.await?;
        server.close().await;
        mobile.close().await;
        fs::remove_dir_all(dir).await?;
        Ok(())
    }

    #[tokio::test]
    async fn file_queue_clears_declines_and_acks_only_the_published_part_of_an_expired_batch() -> Result<()> {
        let dir = std::env::temp_dir().join(format!("rc-file-outcomes-{:032x}", new_id()));
        let (events, mut observed) = mpsc::unbounded_channel();
        let inner = super::super::keep_tests::offline_inner_with_file_events(&dir, Some(events));
        let server = Endpoint::builder(Minimal).relay_mode(RelayMode::Disabled)
            .alpns(vec![FILES_ALPN.to_vec()]).bind().await?;
        let mobile = Endpoint::builder(Minimal).relay_mode(RelayMode::Disabled).bind().await?;
        let addr = server.bound_sockets().into_iter().find(|a| a.is_ipv4()).unwrap();
        let target = EndpointAddr::new(server.id()).with_ip_addr(([127, 0, 0, 1], addr.port()).into());
        let (host, conn) = tokio::join!(
            async { server.accept().await.unwrap().await.unwrap() }, mobile.connect(target, FILES_ALPN),
        );
        let client = Arc::new(Client { inner: inner.clone(), peer: server.id(), connection: Mutex::new(Some(conn?)) });
        let (tx, rx) = mpsc::unbounded_channel();
        let work = tokio::spawn(queue(client, tx.downgrade(), rx));
        let offer = |id, name: &str| Offer { id, kind: EntryKind::File, name: name.into(), len: 3, modified_ms: 42 };
        let peer = async {
            for step in 0..11 {
                let (send, recv) = host.accept_bi().await?;
                let mut stream = Stream { send, recv };
                let request = Request::decode(stream.read().await?)?;
                let reply = match (step, request) {
                    (0 | 1, Request::Pending) => Reply::Incoming(vec![offer(21, "declined.txt")]),
                    (2, Request::Decline { id: 21 }) => Reply::Done,
                    (3, Request::Pending) => Reply::Pending(vec![offer(22, "own.txt")]),
                    (4, Request::Decline { id: 22 }) => Reply::Done,
                    (5, Request::Pending) => Reply::Pending(vec![offer(44, "saved.txt"), offer(45, "expired.txt")]),
                    (6, Request::GetInit { id: 44, offset: 0 }) => {
                        stream.write(Reply::Ready { len: 3, modified_ms: 42, resume_offset: 0 }.encode()?).await?;
                        stream.write(Frame { kind: Kind::Data, payload: Bytes::from_static(b"abc") }).await?;
                        stream.write(Frame { kind: Kind::Finish, payload: Bytes::new() }).await?;
                        stream.send.finish()?;
                        continue;
                    }
                    (7, Request::GetInit { id: 45, offset: 0 }) => Reply::Error { code: 410, message: "文件已失效".into() },
                    (8, Request::Ack { id: 44 }) => Reply::Error { code: 503, message: "receipt unavailable".into() },
                    (9, Request::Pending) => Reply::Pending(vec![offer(44, "saved.txt")]),
                    (10, Request::Ack { id: 44 }) => Reply::Done,
                    other => panic!("unexpected request {other:?}"),
                };
                stream.write(reply.encode()?).await?;
                stream.send.finish()?;
            }
            Ok::<_, anyhow::Error>(())
        };
        let run = async {
            let mut state = PeerState::new();
            state.status = PeerStatus::Online { rtt_ms: 0, path: super::super::PathKind::Direct };
            state.files = Some(tx.clone());
            state.file_hint(&inner, server.id(), rc_proto::proto::EVENT_FILES_PENDING);
            until(&mut observed, "pending", |v| v["count"] == 1 && v["confirm"] == true).await;
            state.file_peer_offline();
            until(&mut observed, "pending", |v| v["count"] == 0).await;
            for confirm in [true, false] {
                tx.send(Command::Check(true)).unwrap();
                let prompt = until(&mut observed, "pending", |v| v["count"] == 1 && v["confirm"] == confirm).await;
                tx.send(Command::Decline(hex_id(&prompt["batch"])?)).unwrap();
                until(&mut observed, "pending", |v| v["count"] == 0).await;
            }

            tx.send(Command::Check(true)).unwrap();
            let waiting = until(&mut observed, "pending", |v| v["count"] == 2).await;
            tx.send(Command::Pull(81, hex_id(&waiting["batch"])?, Some(dir.clone()))).unwrap();
            let jobs = until(&mut observed, "jobs", |v| v["jobs"][0]["state"] == "failed").await;
            assert_eq!(jobs["jobs"][0]["error"], "文件已失效");
            assert_eq!(jobs["jobs"][0]["paths"].as_array().unwrap().len(), 1);
            let saved = dir.canonicalize()?.join("saved.txt");
            assert_eq!(fs::read(&saved).await?, b"abc");
            assert!(!dir.join("expired.txt").exists());
            tx.send(Command::Accept(81, vec![saved], vec![])).unwrap();
            Ok::<_, anyhow::Error>(())
        };
        timeout(Duration::from_secs(10), async { tokio::try_join!(peer, run) }).await??;
        tx.send(Command::Refresh).unwrap();
        // Check/ack runs before this refresh. The previously published item must not return.
        assert!(timeout(Duration::from_secs(3), async {
            loop {
                let (tag, json) = observed.recv().await.unwrap();
                if tag == "pending" {
                    let v: Value = serde_json::from_str(&json).unwrap();
                    return v["count"] == 0;
                }
            }
        }).await?);
        tx.send(Command::Stop).unwrap();
        work.await?;
        server.close().await;
        mobile.close().await;
        fs::remove_dir_all(dir).await?;
        Ok(())
    }

    #[tokio::test]
    async fn mobile_transfer_resumes_both_directions_without_overwriting() -> Result<()> {
        let dir = std::env::temp_dir().join(format!("rc-files-{:032x}", new_id()));
        let inner = super::super::keep_tests::offline_inner(&dir);
        let server = Endpoint::builder(Minimal).relay_mode(RelayMode::Disabled)
            .alpns(vec![FILES_ALPN.to_vec()]).bind().await?;
        let mobile = Endpoint::builder(Minimal).relay_mode(RelayMode::Disabled).bind().await?;
        let addr = server.bound_sockets().into_iter().find(|a| a.is_ipv4()).unwrap();
        let target = EndpointAddr::new(server.id()).with_ip_addr(([127, 0, 0, 1], addr.port()).into());
        let (mut host, conn) = tokio::join!(
            async { server.accept().await.unwrap().await.unwrap() }, mobile.connect(target, FILES_ALPN),
        );
        let mut state = PeerState::new();
        state.met_lan = true;
        state.lan = Some((([127, 0, 0, 1], addr.port()).into(), std::time::Instant::now()));
        inner.peers.lock().unwrap().insert(server.id(), state);
        *inner.endpoint.lock().unwrap() = Some(mobile.clone());
        let client = Arc::new(Client { inner, peer: server.id(), connection: Mutex::new(Some(conn?)) });
        let work = || Work::new(new_id(), client.clone(), None);
        let file = dir.join("example.txt");
        fs::write(&file, b"abcde").await?;
        let remote = FilePath { relative: "example.txt".into() };
        let offer = Offer { id: 44, kind: EntryKind::File, name: remote.relative.clone(), len: 5, modified_ms: 42 };
        let stale = dir.join(format!(".{:032x}.rcpart", offer.id));
        fs::write(&stale, b"stale").await?;
        let peer = async {
            for step in 0..6 {
                if step == 3 {
                    host = server.accept().await.unwrap().await?;
                    assert_eq!(net_util::read_file_identity(&host).await?, "pending:");
                }
                let (send, recv) = host.accept_bi().await?;
                let mut s = Stream { send, recv };
                match (step, Request::decode(s.read().await?)?) {
                    (0, Request::PutInit { file, len: 5, modified_ms, .. }) => {
                        assert_eq!(file, remote);
                        s.write(Reply::Ready { len: 5, modified_ms, resume_offset: 2 }.encode()?).await?;
                        assert_eq!(s.read().await?.payload, b"cde".as_slice());
                        assert_eq!(s.read().await?.kind, Kind::Finish);
                        s.write(Reply::Stored { file }.encode()?).await?;
                    }
                    (1, Request::Pending) => {
                        s.write(Reply::Pending(vec![offer.clone()]).encode()?).await?;
                    }
                    (2 | 3, Request::GetInit { id: 44, offset }) => {
                        assert_eq!(offset, if step == 2 { 0 } else { 2 });
                        s.write(Reply::Ready { len: 5, modified_ms: 42, resume_offset: offset }.encode()?).await?;
                        let data = if step == 2 { &b"12"[..] } else { &b"345"[..] };
                        s.write(Frame { kind: Kind::Data, payload: Bytes::copy_from_slice(data) }).await?;
                        if step == 3 {
                            s.write(Frame { kind: Kind::Finish, payload: Bytes::new() }).await?;
                        }
                    }
                    (4, Request::Ack { id: 44 }) => s.write(Reply::Done.encode()?).await?,
                    (5, Request::PutInit { .. }) =>
                        s.write(Reply::Error { code: 403, message: "destination denied".into() }.encode()?).await?,
                    other => panic!("unexpected request {other:?}"),
                }
                s.send.finish()?;
            }
            Ok::<_, anyhow::Error>(())
        };
        let run = async {
            work().run(Transfer::Send(vec![file.clone()]), &mut Output::default()).await?;
            let mut inbox = Inbox::default();
            inbox.check(&client).await?;
            let mut output = Output::default();
            work().run(Transfer::Pull(inbox.offers.clone(), Some(dir.clone())), &mut output).await?;
            assert_eq!(fs::read(&file).await?, b"abcde");
            assert_eq!(fs::read(&output.files[0].0).await?, b"12345");
            assert!(inbox.published.is_empty());
            inbox.published.insert(output.files[0].1);
            inbox.ack(&client).await?;
            assert!(inbox.published.is_empty());
            assert_eq!(fs::read(&stale).await?, b"stale");
            fs::remove_file(&stale).await?;
            let err = work().run(Transfer::Send(vec![file.clone()]), &mut Output::default()).await.unwrap_err();
            assert!(matches!(err.downcast_ref::<RemoteFailure>(), Some(RemoteFailure(403))));
            assert_eq!(err.root_cause().to_string(), "destination denied");
            assert!(denied(&std::io::Error::from(ErrorKind::PermissionDenied).into()));
            assert!(!dir.read_dir()?.any(|e| e.unwrap().path().extension().is_some_and(|ext| ext == "rcpart")));
            Ok::<_, anyhow::Error>(())
        };
        timeout(Duration::from_secs(10), async { tokio::try_join!(peer, run) }).await??;
        server.close().await;
        mobile.close().await;
        fs::remove_dir_all(dir).await?;
        Ok(())
    }

    #[tokio::test]
    async fn pull_reports_pending_file_entries_and_monotonic_download_progress() -> Result<()> {
        let dir = std::env::temp_dir().join(format!("rc-file-progress-{:032x}", new_id()));
        let (events, mut observed) = mpsc::unbounded_channel();
        let inner = super::super::keep_tests::offline_inner_with_file_events(&dir, Some(events));
        let server = Endpoint::builder(Minimal).relay_mode(RelayMode::Disabled)
            .alpns(vec![FILES_ALPN.to_vec()]).bind().await?;
        let mobile = Endpoint::builder(Minimal).relay_mode(RelayMode::Disabled).bind().await?;
        let addr = server.bound_sockets().into_iter().find(|a| a.is_ipv4()).unwrap();
        let target = EndpointAddr::new(server.id()).with_ip_addr(([127, 0, 0, 1], addr.port()).into());
        let (host, conn) = tokio::join!(
            async { server.accept().await.unwrap().await.unwrap() }, mobile.connect(target, FILES_ALPN),
        );
        let client = Arc::new(Client { inner: inner.clone(), peer: server.id(), connection: Mutex::new(Some(conn?)) });
        let (tx, rx) = mpsc::unbounded_channel();
        let work = tokio::spawn(queue(client, tx.downgrade(), rx));

        let peer = async {
            for step in 0..2 {
                let (send, recv) = host.accept_bi().await?;
                let mut stream = Stream { send, recv };
                match (step, Request::decode(stream.read().await?)?) {
                    (0, Request::Pending) => {
                        let offer = Offer {
                            id: 99,
                            kind: EntryKind::File,
                            name: "remote-control-1.3.17.apk".into(),
                            len: 10,
                            modified_ms: 100,
                        };
                        stream.write(Reply::Pending(vec![offer]).encode()?).await?;
                    }
                    (1, Request::GetInit { id: 99, offset: 0 }) => {
                        stream.write(Reply::Ready { len: 10, modified_ms: 100, resume_offset: 0 }.encode()?).await?;
                        stream.write(Frame { kind: Kind::Data, payload: Bytes::from_static(b"1234") }).await?;
                        tokio::time::sleep(Duration::from_millis(60)).await;
                        stream.write(Frame { kind: Kind::Data, payload: Bytes::from_static(b"567890") }).await?;
                        stream.write(Frame { kind: Kind::Finish, payload: Bytes::new() }).await?;
                    }
                    other => panic!("unexpected request {other:?}"),
                }
                stream.send.finish()?;
            }
            Ok::<_, anyhow::Error>(())
        };

        let run = async {
            tx.send(Command::Check(true)).unwrap();
            let pending = until(&mut observed, "pending", |v| v["count"] == 1).await;
            assert_eq!(pending["files"][0]["name"], "remote-control-1.3.17.apk");
            assert_eq!(pending["files"][0]["bytes"], 10);

            tx.send(Command::Pull(501, hex_id(&pending["batch"])?, Some(dir.clone()))).unwrap();
            let mut progress_steps = Vec::new();
            loop {
                let (tag, json) = observed.recv().await.unwrap();
                if tag != "jobs" {
                    continue;
                }
                let v: Value = serde_json::from_str(&json)?;
                let job = &v["jobs"][0];
                let done = job["doneBytes"].as_u64().unwrap();
                let total = job["totalBytes"].as_u64().unwrap();
                assert_eq!(total, 10);
                if let Some(&prev) = progress_steps.last() {
                    assert!(done >= prev, "doneBytes must be monotonic: {done} < {prev}");
                }
                progress_steps.push(done);
                if job["state"] == "completed" {
                    assert_eq!(done, 10);
                    break;
                }
            }
            assert!(progress_steps.contains(&4), "expected mid-stream progress update, got {progress_steps:?}");
            Ok::<_, anyhow::Error>(())
        };

        timeout(Duration::from_secs(10), async { tokio::try_join!(peer, run) }).await??;
        tx.send(Command::Stop).unwrap();
        work.await?;
        server.close().await;
        mobile.close().await;
        fs::remove_dir_all(dir).await?;
        Ok(())
    }
}
