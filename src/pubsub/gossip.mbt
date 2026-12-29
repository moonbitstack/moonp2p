///|
/// Tunable GossipSub v1.1 & v1.2 mesh degree and bandwidth parameters.
#derive(Eq, Debug)
pub(all) struct GossipParams {
  d : Int32
  d_low : Int32
  d_high : Int32
  d_score : Int32
  d_out : Int32
  d_lazy : Int32
  prune_backoff_ms : UInt64
  idontwant_min_bytes : Int32
}

///|
/// Default GossipSub v1.1/v1.2 mesh parameters (`D=6, D_low=4, D_high=12, D_out=2`).
pub fn GossipParams::default() -> GossipParams {
  {
    d: 6,
    d_low: 4,
    d_high: 12,
    d_score: 4,
    d_out: 2,
    d_lazy: 6,
    prune_backoff_ms: 60000UL,
    idontwant_min_bytes: 1024,
  }
}

///|
/// Resolve a three-layer GossipParams using `@moonknob.Merge`.
#callsite(autofill(loc))
pub fn GossipParams::resolve(
  base? : GossipParams,
  d? : Int32,
  d_low? : Int32,
  d_high? : Int32,
  d_score? : Int32,
  d_out? : Int32,
  d_lazy? : Int32,
  prune_backoff_ms? : UInt64,
  idontwant_min_bytes? : Int32,
  wins~ : @moonknob.Wins = @moonknob.Wins::Extra,
  clash~ : @moonknob.OnClash[GossipParams] = @moonknob.OnClash::Ignore,
  loc~ : SourceLoc,
) -> GossipParams {
  let b = base.unwrap_or(GossipParams::default())
  let m = @moonknob.Merge::new(wins)
  let merged : GossipParams = {
    d: m.pick("d", b.d, d),
    d_low: m.pick("d_low", b.d_low, d_low),
    d_high: m.pick("d_high", b.d_high, d_high),
    d_score: m.pick("d_score", b.d_score, d_score),
    d_out: m.pick("d_out", b.d_out, d_out),
    d_lazy: m.pick("d_lazy", b.d_lazy, d_lazy),
    prune_backoff_ms: m.pick(
      "prune_backoff_ms",
      b.prune_backoff_ms,
      prune_backoff_ms,
    ),
    idontwant_min_bytes: m.pick(
      "idontwant_min_bytes",
      b.idontwant_min_bytes,
      idontwant_min_bytes,
    ),
  }
  m.settle(clash, b, merged, "GossipParams", loc~)
}

///|
/// GossipSub v1.1 & v1.2 node supporting mesh heartbeat self-healing, `IHAVE`/`IWANT`,
/// `PX` peer exchange, backoff timers, `P1`-`P7` scoring, and v1.2 `IDONTWANT` suppression.
pub struct GossipSub {
  local_id : @id.PeerId
  params : GossipParams
  topics : Map[String, Bool]
  mesh : Map[String, Array[@id.PeerId]]
  known_peers : Map[String, Array[@id.PeerId]]
  seen : Map[Bytes, Bool]
  backoff_until : Map[String, UInt64]
  dont_want : Map[Bytes, Array[@id.PeerId]]
  mcache : Map[Bytes, GossipMessage]
  scorer : PeerScorer
}

///|
/// Create a node for the local PeerId.
pub fn GossipSub::new(
  local_id : @id.PeerId,
  params~ : GossipParams = GossipParams::default(),
  score_params~ : ScoreParams = ScoreParams::default(),
) -> GossipSub {
  {
    local_id,
    params,
    topics: Map([]),
    mesh: Map([]),
    known_peers: Map([]),
    seen: Map([]),
    backoff_until: Map([]),
    dont_want: Map([]),
    mcache: Map([]),
    scorer: PeerScorer::new(params=score_params),
  }
}

///|
/// Join a topic so incoming messages on it are accepted.
pub fn GossipSub::subscribe(self : GossipSub, topic : String) -> Unit {
  self.topics[topic] = true
}

///|
/// Register a peer known to subscribe to `topic`.
pub fn GossipSub::add_topic_peer(
  self : GossipSub,
  topic : String,
  peer : @id.PeerId,
) -> Unit {
  let peers = self.known_peers.get(topic).unwrap_or([])
  if !peers.contains(peer) && peer != self.local_id {
    peers.push(peer)
  }
  self.known_peers[topic] = peers
}

///|
/// Add a peer to the topic mesh.
pub fn GossipSub::graft(
  self : GossipSub,
  topic : String,
  peer : @id.PeerId,
) -> Unit {
  let peers = self.mesh.get(topic).unwrap_or([])
  if !peers.contains(peer) {
    peers.push(peer)
  }
  self.mesh[topic] = peers
  self.add_topic_peer(topic, peer)
}

///|
/// Remove a peer from the topic mesh.
pub fn GossipSub::prune(
  self : GossipSub,
  topic : String,
  peer : @id.PeerId,
) -> Unit {
  match self.mesh.get(topic) {
    Some(peers) => self.mesh[topic] = peers.filter(fn(p) { p != peer })
    None => ()
  }
}

///|
/// Prune a peer with a backoff deadline and return a `PRUNE` control frame carrying PX peers.
pub fn GossipSub::prune_with_backoff(
  self : GossipSub,
  topic : String,
  peer : @id.PeerId,
  now_ms : UInt64,
) -> ControlMsg {
  self.prune(topic, peer)
  let bkey = topic + "|" + peer.to_base58()
  self.backoff_until[bkey] = now_ms + self.params.prune_backoff_ms
  let px = self.known_peers
    .get(topic)
    .unwrap_or([])
    .filter(fn(p) { p != peer && !self.scorer.is_graylisted(p) })
  ControlMsg::Prune(topic~, peers=px, backoff_ms=self.params.prune_backoff_ms)
}

///|
/// Create a message and return the current mesh targets (skipping peers that sent `IDONTWANT`).
pub fn GossipSub::publish(
  self : GossipSub,
  topic : String,
  seqno : UInt64,
  data : Bytes,
) -> (GossipMessage, Array[@id.PeerId]) {
  let msg : GossipMessage = { topic, from: self.local_id, seqno, data, }
  let mid = msg.message_id()
  self.seen[mid] = true
  self.mcache[mid] = msg
  let skip = self.dont_want.get(mid).unwrap_or([])
  let targets = self.mesh
    .get(topic)
    .unwrap_or([])
    .filter(fn(p) { !skip.contains(p) })
  (msg, targets)
}

///|
/// Flood-publish a message to all known topic peers above the publish score threshold.
pub fn GossipSub::flood_publish(
  self : GossipSub,
  topic : String,
  seqno : UInt64,
  data : Bytes,
) -> (GossipMessage, Array[@id.PeerId]) {
  let msg : GossipMessage = { topic, from: self.local_id, seqno, data, }
  let mid = msg.message_id()
  self.seen[mid] = true
  self.mcache[mid] = msg
  let targets = self.known_peers
    .get(topic)
    .unwrap_or([])
    .filter(fn(p) {
      self.scorer.score(p) >= self.scorer.params.publish_threshold
    })
  (msg, targets)
}

///|
/// Accept a message once per id while subscribed; duplicates and unknown topics return false.
pub fn GossipSub::receive(self : GossipSub, msg : GossipMessage) -> Bool {
  if !self.topics.get(msg.topic).unwrap_or(false) {
    return false
  }
  let mid = msg.message_id()
  if self.seen.get(mid).unwrap_or(false) {
    return false
  }
  self.seen[mid] = true
  self.mcache[mid] = msg
  true
}

///|
/// Receive a message with explicit validator verdict, updating `P2`/`P4` peer scores
/// and optionally emitting an `IDONTWANT` control frame for large payloads (v1.2).
pub fn GossipSub::receive_validated(
  self : GossipSub,
  from_peer : @id.PeerId,
  msg : GossipMessage,
  verdict : ValidationResult,
) -> (Bool, ControlMsg?) {
  if self.scorer.is_graylisted(from_peer) {
    return (false, None)
  }
  match verdict {
    Reject => {
      self.scorer.record_invalid(from_peer)
      (false, None)
    }
    Ignore => (false, None)
    Accept => {
      let ok = self.receive(msg)
      if !ok {
        return (false, None)
      }
      self.scorer.record_first_delivery(from_peer)
      let idw = if msg.data.length() >= self.params.idontwant_min_bytes {
        Some(ControlMsg::IDontWant(message_ids=[msg.message_id()]))
      } else {
        None
      }
      (true, idw)
    }
  }
}

///|
/// Record an incoming `IDONTWANT` from `peer` so future forwards of those IDs skip `peer`.
pub fn GossipSub::handle_idontwant(
  self : GossipSub,
  peer : @id.PeerId,
  message_ids : Array[Bytes],
) -> Unit {
  for mid in message_ids {
    let list = self.dont_want.get(mid).unwrap_or([])
    if !list.contains(peer) {
      list.push(peer)
    }
    self.dont_want[mid] = list
  }
}

///|
/// True when `peer` already advertised `IDONTWANT` for `message_id`.
pub fn GossipSub::should_skip_forward(
  self : GossipSub,
  peer : @id.PeerId,
  message_id : Bytes,
) -> Bool {
  self.dont_want.get(message_id).unwrap_or([]).contains(peer)
}

///|
/// Run one GossipSub heartbeat: decay scores, prune graylisted/excess peers above `D_high`,
/// and graft qualified peers when mesh degree falls below `D_low`. Returns emitted controls.
pub fn GossipSub::heartbeat(
  self : GossipSub,
  now_ms : UInt64,
) -> Array[(@id.PeerId, ControlMsg)] {
  let out : Array[(@id.PeerId, ControlMsg)] = []
  self.scorer.decay()
  for topic, _ in self.topics {
    let current = self.mesh.get(topic).unwrap_or([])
    let kept : Array[@id.PeerId] = []
    for p in current {
      if self.scorer.is_graylisted(p) {
        out.push(
          (
            p,
            ControlMsg::Prune(
              topic~,
              peers=[],
              backoff_ms=self.params.prune_backoff_ms,
            ),
          ),
        )
      } else {
        kept.push(p)
        self.scorer.add_mesh_time(p, 1.0)
      }
    }
    while kept.length() > self.params.d_high {
      let dropped = kept.pop().unwrap()
      out.push(
        (
          dropped,
          ControlMsg::Prune(
            topic~,
            peers=[],
            backoff_ms=self.params.prune_backoff_ms,
          ),
        ),
      )
    }
    if kept.length() < self.params.d_low {
      let candidates = self.known_peers.get(topic).unwrap_or([])
      for c in candidates {
        if kept.length() >= self.params.d {
          break
        }
        let bkey = topic + "|" + c.to_base58()
        let until = self.backoff_until.get(bkey).unwrap_or(0UL)
        if !kept.contains(c) && !self.scorer.is_graylisted(c) && now_ms >= until {
          kept.push(c)
          out.push((c, ControlMsg::Graft(topic~)))
        }
      }
    }
    self.mesh[topic] = kept
  }
  out
}

///|
/// Return the current mesh peers for `topic`.
pub fn GossipSub::mesh_peers(
  self : GossipSub,
  topic : String,
) -> Array[@id.PeerId] {
  self.mesh.get(topic).unwrap_or([])
}
