///|
/// GossipSub v1.1 `P1`-`P7` peer scoring weights and threshold parameters.
#derive(Eq, Debug)
pub(all) struct ScoreParams {
  p1_time_in_mesh_weight : Double
  p1_time_in_mesh_cap : Double
  p2_first_delivery_weight : Double
  p2_first_delivery_cap : Double
  p3_mesh_delivery_weight : Double
  p3_mesh_delivery_threshold : Double
  p3b_mesh_failure_weight : Double
  p4_invalid_msg_weight : Double
  p5_app_weight : Double
  p6_ip_colocation_weight : Double
  p6_ip_colocation_threshold : Int32
  p7_behaviour_weight : Double
  decay : Double
  gossip_threshold : Double
  publish_threshold : Double
  graylist_threshold : Double
}

///|
/// Conservative default GossipSub v1.1 scoring parameters.
pub fn ScoreParams::default() -> ScoreParams {
  {
    p1_time_in_mesh_weight: 0.5,
    p1_time_in_mesh_cap: 100.0,
    p2_first_delivery_weight: 1.0,
    p2_first_delivery_cap: 50.0,
    p3_mesh_delivery_weight: -1.0,
    p3_mesh_delivery_threshold: 1.0,
    p3b_mesh_failure_weight: -0.5,
    p4_invalid_msg_weight: -10.0,
    p5_app_weight: 1.0,
    p6_ip_colocation_weight: -5.0,
    p6_ip_colocation_threshold: 2,
    p7_behaviour_weight: -10.0,
    decay: 0.9,
    gossip_threshold: -10.0,
    publish_threshold: -50.0,
    graylist_threshold: -100.0,
  }
}

///|
/// Per-peer counters driving the `P1`-`P7` score formula.
#derive(Eq, Debug)
pub(all) struct PeerCounters {
  mut time_in_mesh : Double
  mut first_deliveries : Double
  mut mesh_deliveries : Double
  mut mesh_failures : Double
  mut invalid_messages : Double
  mut app_score : Double
  mut ip_colocation : Int32
  mut behaviour_penalty : Double
}

///|
fn PeerCounters::zero() -> PeerCounters {
  {
    time_in_mesh: 0.0,
    first_deliveries: 0.0,
    mesh_deliveries: 0.0,
    mesh_failures: 0.0,
    invalid_messages: 0.0,
    app_score: 0.0,
    ip_colocation: 0,
    behaviour_penalty: 0.0,
  }
}

///|
/// GossipSub v1.1 `P1`-`P7` anti-sybil peer scoring engine.
pub struct PeerScorer {
  params : ScoreParams
  peers : Map[String, PeerCounters]
}

///|
/// Create a new peer scorer using `params`.
pub fn PeerScorer::new(
  params~ : ScoreParams = ScoreParams::default(),
) -> PeerScorer {
  { params, peers: Map([]), }
}

///|
fn PeerScorer::entry(self : PeerScorer, peer : @id.PeerId) -> PeerCounters {
  let k = peer.to_base58()
  match self.peers.get(k) {
    Some(c) => c
    None => {
      let c = PeerCounters::zero()
      self.peers[k] = c
      c
    }
  }
}

///|
/// Record time-in-mesh tick (`P1`).
pub fn PeerScorer::add_mesh_time(
  self : PeerScorer,
  peer : @id.PeerId,
  ticks : Double,
) -> Unit {
  let c = self.entry(peer)
  let next = c.time_in_mesh + ticks
  c.time_in_mesh = if next > self.params.p1_time_in_mesh_cap {
    self.params.p1_time_in_mesh_cap
  } else {
    next
  }
}

///|
/// Record a first-seen valid message delivery (`P2` & `P3`).
pub fn PeerScorer::record_first_delivery(
  self : PeerScorer,
  peer : @id.PeerId,
) -> Unit {
  let c = self.entry(peer)
  let next = c.first_deliveries + 1.0
  c.first_deliveries = if next > self.params.p2_first_delivery_cap {
    self.params.p2_first_delivery_cap
  } else {
    next
  }
  c.mesh_deliveries = c.mesh_deliveries + 1.0
}

///|
/// Record a mesh delivery failure deficit (`P3b`).
pub fn PeerScorer::record_mesh_failure(
  self : PeerScorer,
  peer : @id.PeerId,
  amount : Double,
) -> Unit {
  let c = self.entry(peer)
  c.mesh_failures = c.mesh_failures + amount
}

///|
/// Record an invalid message (`P4`, squared penalty).
pub fn PeerScorer::record_invalid(self : PeerScorer, peer : @id.PeerId) -> Unit {
  let c = self.entry(peer)
  c.invalid_messages = c.invalid_messages + 1.0
}

///|
/// Set the application-specific peer score (`P5`).
pub fn PeerScorer::set_app_score(
  self : PeerScorer,
  peer : @id.PeerId,
  score : Double,
) -> Unit {
  self.entry(peer).app_score = score
}

///|
/// Set the number of peers colocated on the same IP prefix (`P6`).
pub fn PeerScorer::set_ip_colocation(
  self : PeerScorer,
  peer : @id.PeerId,
  colocated_count : Int32,
) -> Unit {
  self.entry(peer).ip_colocation = colocated_count
}

///|
/// Record a protocol behavioral violation (`P7`).
pub fn PeerScorer::penalize_behaviour(
  self : PeerScorer,
  peer : @id.PeerId,
  amount : Double,
) -> Unit {
  let c = self.entry(peer)
  c.behaviour_penalty = c.behaviour_penalty + amount
}

///|
/// Decay all time-weighted counters once per heartbeat interval.
pub fn PeerScorer::decay(self : PeerScorer) -> Unit {
  let d = self.params.decay
  for _, c in self.peers {
    c.first_deliveries = c.first_deliveries * d
    c.mesh_deliveries = c.mesh_deliveries * d
    c.invalid_messages = c.invalid_messages * d
    c.behaviour_penalty = c.behaviour_penalty * d
  }
}

///|
/// Compute the composite `P1`-`P7` score for `peer`.
pub fn PeerScorer::score(self : PeerScorer, peer : @id.PeerId) -> Double {
  let c = match self.peers.get(peer.to_base58()) {
    Some(x) => x
    None => return 0.0
  }
  let p = self.params
  let p1 = p.p1_time_in_mesh_weight * c.time_in_mesh
  let p2 = p.p2_first_delivery_weight * c.first_deliveries
  let deficit = if c.mesh_deliveries < p.p3_mesh_delivery_threshold {
    let d = p.p3_mesh_delivery_threshold - c.mesh_deliveries
    d * d
  } else {
    0.0
  }
  let p3 = p.p3_mesh_delivery_weight * deficit
  let p3b = p.p3b_mesh_failure_weight * c.mesh_failures
  let p4 = p.p4_invalid_msg_weight * c.invalid_messages * c.invalid_messages
  let p5 = p.p5_app_weight * c.app_score
  let excess = if c.ip_colocation > p.p6_ip_colocation_threshold {
    (c.ip_colocation - p.p6_ip_colocation_threshold).to_double()
  } else {
    0.0
  }
  let p6 = p.p6_ip_colocation_weight * excess * excess
  let p7 = p.p7_behaviour_weight * c.behaviour_penalty * c.behaviour_penalty
  p1 + p2 + p3 + p3b + p4 + p5 + p6 + p7
}

///|
/// True when `peer` falls below the graylist threshold and should be ignored.
pub fn PeerScorer::is_graylisted(self : PeerScorer, peer : @id.PeerId) -> Bool {
  self.score(peer) < self.params.graylist_threshold
}

///|
/// True when `peer` falls below the gossip threshold and should receive no IHAVE/IWANT.
pub fn PeerScorer::is_gossip_blocked(
  self : PeerScorer,
  peer : @id.PeerId,
) -> Bool {
  self.score(peer) < self.params.gossip_threshold
}
