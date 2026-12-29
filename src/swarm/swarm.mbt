///|
/// Transport families a Swarm can dial.
#derive(Eq, Debug)
pub(all) enum TransportKind {
  Tcp
  Quic
  WebRtc
}

///|
/// A dialable transport implementation.
pub(open) trait Transport {
  fn kind(Self) -> TransportKind
  fn can_dial(Self, @id.Multiaddr) -> Bool
}

///|
/// Peer connection manager, transport selector, behaviour host, and CRDT-synced address book.
pub struct Swarm {
  local_id : @id.PeerId
  peers : Map[String, Array[@id.Multiaddr]]
  state : @doc.DocCrdt
  transports : Array[&Transport]
  behaviours : Array[&NetworkBehaviour]
  config : SwarmConfig
  limits : ConnLimits
  observed : Map[String, Array[String]]
}

///|
/// Create a Swarm for the local PeerId using optional `config`.
pub fn Swarm::new(
  local_id : @id.PeerId,
  config~ : SwarmConfig = SwarmConfig::default(),
) -> Swarm {
  let rep = local_id.to_base58()
  {
    local_id,
    peers: Map([]),
    state: @mooncrdt.doc(rep),
    transports: [],
    behaviours: [],
    config,
    limits: ConnLimits::new(config),
    observed: Map([]),
  }
}

///|
/// Register a dialable transport on this Swarm.
pub fn Swarm::register_transport(self : Swarm, transport : &Transport) -> Unit {
  self.transports.push(transport)
}

///|
/// Register a `NetworkBehaviour` plugin on this Swarm.
pub fn Swarm::register_behaviour(
  self : Swarm,
  behaviour : &NetworkBehaviour,
) -> Unit {
  self.behaviours.push(behaviour)
}

///|
/// Return all protocol IDs advertised by registered behaviours.
pub fn Swarm::advertised_protocols(self : Swarm) -> Array[String] {
  let out : Array[String] = []
  for b in self.behaviours {
    for p in b.protocols() {
      if !out.contains(p) {
        out.push(p)
      }
    }
  }
  out
}

///|
/// Notify quota guard and all behaviours of a newly established connection.
pub fn Swarm::notify_connected(
  self : Swarm,
  peer : @id.PeerId,
  addr : @id.Multiaddr,
) -> Unit raise SwarmError {
  self.limits.open_conn(peer)
  self.add_peer_addr(peer, addr)
  for b in self.behaviours {
    b.on_connected(peer, addr)
  }
}

///|
/// Notify quota guard and all behaviours of a closed connection.
pub fn Swarm::notify_disconnected(self : Swarm, peer : @id.PeerId) -> Unit {
  self.limits.close_conn(peer)
  for b in self.behaviours {
    b.on_disconnected(peer)
  }
}

///|
/// Route an inbound substream payload to the first behaviour claiming `protocol`.
pub fn Swarm::dispatch_stream(
  self : Swarm,
  peer : @id.PeerId,
  protocol : String,
  payload : BytesView,
) -> Bytes? raise SwarmError {
  self.limits.open_stream(peer, protocol)
  let mut reply : Bytes? = None
  for b in self.behaviours {
    if b.protocols().contains(protocol) {
      reply = b.on_stream(peer, protocol, payload)
      break
    }
  }
  self.limits.close_stream(peer, protocol)
  reply
}

///|
/// Poll all registered behaviours at monotonic timestamp `now_ms`.
pub fn Swarm::poll(self : Swarm, now_ms : UInt64) -> Array[SwarmAction] {
  let actions : Array[SwarmAction] = []
  for b in self.behaviours {
    for act in b.poll(now_ms) {
      actions.push(act)
    }
  }
  actions
}

///|
/// Record an external address observed by `reporter` for majority-vote consensus.
pub fn Swarm::record_observed_addr(
  self : Swarm,
  reporter : @id.PeerId,
  addr : @id.Multiaddr,
) -> Unit {
  let akey = addr.to_string()
  let rkey = reporter.to_base58()
  let voters = self.observed.get(akey).unwrap_or([])
  if !voters.contains(rkey) {
    voters.push(rkey)
  }
  self.observed[akey] = voters
}

///|
/// Return external addresses confirmed by at least `min_votes` distinct reporters.
pub fn Swarm::external_addrs(
  self : Swarm,
  min_votes~ : Int32 = 2,
) -> Array[@id.Multiaddr] {
  let out : Array[@id.Multiaddr] = []
  for addr_str, voters in self.observed {
    if voters.length() >= min_votes {
      let parsed = @id.Multiaddr::parse(addr_str[:]) catch { _ => continue }
      out.push(parsed)
    }
  }
  out
}

///|
/// Select the first registered transport capable of dialing `addr`.
pub fn Swarm::select_transport(
  self : Swarm,
  addr : @id.Multiaddr,
) -> TransportKind? {
  for tr in self.transports {
    if tr.can_dial(addr) {
      return Some(tr.kind())
    }
  }
  None
}

///|
/// Record a known listen address for a peer at a logical timestamp.
pub fn Swarm::add_peer_addr(
  self : Swarm,
  peer : @id.PeerId,
  addr : @id.Multiaddr,
  now_ms~ : UInt64 = 1UL,
) -> Unit {
  let key = peer.to_base58()
  let list = self.peers.get(key).unwrap_or([])
  if !list.contains(addr) {
    list.push(addr)
  }
  self.peers[key] = list
  self.state.put(key, @doc.DocValue::Str(addr.to_string()), now_ms~)
}

///|
/// Number of peers with at least one stored address.
pub fn Swarm::peer_count(self : Swarm) -> Int32 {
  self.peers.length()
}

///|
/// Encode a CRDT delta with the state not yet seen by other.
pub fn Swarm::export_state_delta(self : Swarm, other : Swarm) -> Bytes {
  @doc.encode_delta(self.state.delta_since(other.state.state_vector()))
}

///|
/// Apply an encoded delta, returning false when it is malformed.
pub fn Swarm::apply_state_delta(self : Swarm, wire : BytesView) -> Bool {
  let ops = @doc.decode_delta(wire) catch { _ => return false }
  self.state.apply_delta(ops)
  true
}

///|
/// Read the last synced address string for a peer.
pub fn Swarm::get_synced_addr(self : Swarm, peer : @id.PeerId) -> String? {
  match self.state.get(peer.to_base58()) {
    Some(@doc.DocValue::Str(s)) => Some(s)
    _ => None
  }
}
