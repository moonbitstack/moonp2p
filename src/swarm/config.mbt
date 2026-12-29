///|
/// Errors raised while decoding Swarm control protocols or enforcing connection/stream limits.
#derive(Eq, Debug)
pub(all) suberror SwarmError {
  Malformed(String)
  InvalidPingLength(Int32)
  LimitExceeded(String)
}

///|
pub impl @moonward.ErrorClassified for SwarmError with fn error_class(self) {
  match self {
    Malformed(_) | InvalidPingLength(_) => @moonward.ErrorClass::Refused
    LimitExceeded(_) => @moonward.ErrorClass::Exceeded
  }
}

///|
/// Configurable connection, stream, and timeout knobs for a Swarm.
#derive(Eq, Debug)
pub(all) struct SwarmConfig {
  max_connections : Int32
  max_per_peer : Int32
  max_pending_inbound : Int32
  max_streams_per_peer : Int32
  max_streams_per_proto : Int32
  dial_timeout_ms : Int32
  ping_interval_ms : Int32
}

///|
/// Default Swarm configuration preset.
pub fn SwarmConfig::default() -> SwarmConfig {
  {
    max_connections: 256,
    max_per_peer: 4,
    max_pending_inbound: 32,
    max_streams_per_peer: 64,
    max_streams_per_proto: 128,
    dial_timeout_ms: 10000,
    ping_interval_ms: 15000,
  }
}

///|
/// Resolve a three-layer SwarmConfig using `@moonknob.Merge`.
#callsite(autofill(loc))
pub fn SwarmConfig::resolve(
  base? : SwarmConfig,
  max_connections? : Int32,
  max_per_peer? : Int32,
  max_pending_inbound? : Int32,
  max_streams_per_peer? : Int32,
  max_streams_per_proto? : Int32,
  dial_timeout_ms? : Int32,
  ping_interval_ms? : Int32,
  wins~ : @moonknob.Wins = @moonknob.Wins::Extra,
  clash~ : @moonknob.OnClash[SwarmConfig] = @moonknob.OnClash::Ignore,
  loc~ : SourceLoc,
) -> SwarmConfig {
  let d = SwarmConfig::default()
  let b = base.unwrap_or(d)
  let m = @moonknob.Merge::new(wins)
  let merged : SwarmConfig = {
    max_connections: m.pick(
      "max_connections",
      b.max_connections,
      max_connections,
    ),
    max_per_peer: m.pick("max_per_peer", b.max_per_peer, max_per_peer),
    max_pending_inbound: m.pick(
      "max_pending_inbound",
      b.max_pending_inbound,
      max_pending_inbound,
    ),
    max_streams_per_peer: m.pick(
      "max_streams_per_peer",
      b.max_streams_per_peer,
      max_streams_per_peer,
    ),
    max_streams_per_proto: m.pick(
      "max_streams_per_proto",
      b.max_streams_per_proto,
      max_streams_per_proto,
    ),
    dial_timeout_ms: m.pick(
      "dial_timeout_ms",
      b.dial_timeout_ms,
      dial_timeout_ms,
    ),
    ping_interval_ms: m.pick(
      "ping_interval_ms",
      b.ping_interval_ms,
      ping_interval_ms,
    ),
  }
  m.settle(clash, b, merged, "SwarmConfig", loc~)
}

///|
/// Stateful connection and substream quota guard.
pub struct ConnLimits {
  config : SwarmConfig
  mut total_conns : Int32
  mut pending_inbound : Int32
  per_peer : Map[String, Int32]
  streams_per_peer : Map[String, Int32]
  streams_per_proto : Map[String, Int32]
}

///|
/// Create a new quota guard enforcing `config`.
pub fn ConnLimits::new(config : SwarmConfig) -> ConnLimits {
  {
    config,
    total_conns: 0,
    pending_inbound: 0,
    per_peer: Map([]),
    streams_per_peer: Map([]),
    streams_per_proto: Map([]),
  }
}

///|
/// Admit an inbound pending handshake slot, raising `LimitExceeded` when saturated.
pub fn ConnLimits::accept_pending_inbound(
  self : ConnLimits,
) -> Unit raise SwarmError {
  if self.pending_inbound >= self.config.max_pending_inbound {
    raise LimitExceeded("pending inbound limit exceeded")
  }
  self.pending_inbound = self.pending_inbound + 1
}

///|
/// Release one pending inbound handshake slot.
pub fn ConnLimits::release_pending_inbound(self : ConnLimits) -> Unit {
  if self.pending_inbound > 0 {
    self.pending_inbound = self.pending_inbound - 1
  }
}

///|
/// Admit an established connection for `peer`, raising `LimitExceeded` when over quota.
pub fn ConnLimits::open_conn(
  self : ConnLimits,
  peer : @id.PeerId,
) -> Unit raise SwarmError {
  if self.total_conns >= self.config.max_connections {
    raise LimitExceeded("max_connections exceeded")
  }
  let key = peer.to_base58()
  let cur = self.per_peer.get(key).unwrap_or(0)
  if cur >= self.config.max_per_peer {
    raise LimitExceeded("max_per_peer exceeded")
  }
  self.total_conns = self.total_conns + 1
  self.per_peer[key] = cur + 1
}

///|
/// Release one established connection for `peer`.
pub fn ConnLimits::close_conn(self : ConnLimits, peer : @id.PeerId) -> Unit {
  let key = peer.to_base58()
  let cur = self.per_peer.get(key).unwrap_or(0)
  if cur > 0 {
    self.per_peer[key] = cur - 1
    if self.total_conns > 0 {
      self.total_conns = self.total_conns - 1
    }
  }
}

///|
/// Admit a substream for `(peer, proto)`, raising `LimitExceeded` when over quota.
pub fn ConnLimits::open_stream(
  self : ConnLimits,
  peer : @id.PeerId,
  proto : String,
) -> Unit raise SwarmError {
  let pkey = peer.to_base58()
  let pc = self.streams_per_peer.get(pkey).unwrap_or(0)
  if pc >= self.config.max_streams_per_peer {
    raise LimitExceeded("max_streams_per_peer exceeded")
  }
  let prc = self.streams_per_proto.get(proto).unwrap_or(0)
  if prc >= self.config.max_streams_per_proto {
    raise LimitExceeded("max_streams_per_proto exceeded")
  }
  self.streams_per_peer[pkey] = pc + 1
  self.streams_per_proto[proto] = prc + 1
}

///|
/// Release one substream for `(peer, proto)`.
pub fn ConnLimits::close_stream(
  self : ConnLimits,
  peer : @id.PeerId,
  proto : String,
) -> Unit {
  let pkey = peer.to_base58()
  let pc = self.streams_per_peer.get(pkey).unwrap_or(0)
  if pc > 0 {
    self.streams_per_peer[pkey] = pc - 1
  }
  let prc = self.streams_per_proto.get(proto).unwrap_or(0)
  if prc > 0 {
    self.streams_per_proto[proto] = prc - 1
  }
}

///|
/// Total active established connections tracked by this guard.
pub fn ConnLimits::active_connections(self : ConnLimits) -> Int32 {
  self.total_conns
}
