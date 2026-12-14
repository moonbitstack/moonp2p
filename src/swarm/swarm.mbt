///|
#derive(Eq, Debug)
pub(all) enum TransportKind {
  Tcp
  Quic
  WebRtc
}

///|
#derive(Eq, Debug)
pub(all) struct IdentifyInfo {
  protocol_version : String
  agent_version : String
  listen_addrs : Array[@id.Multiaddr]
  protocols : Array[String]
}

///|
pub(open) trait Transport {
  fn kind(Self) -> TransportKind
  fn can_dial(Self, @id.Multiaddr) -> Bool
}

///|
pub struct Swarm {
  local_id : @id.PeerId
  peers : Map[String, Array[@id.Multiaddr]]
  state : @doc.DocCrdt
}

///|
pub fn Swarm::new(local_id : @id.PeerId) -> Swarm {
  let rep = local_id.to_base58()
  { local_id, peers: Map([]), state: @mooncrdt.doc(rep), }
}

///|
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
pub fn Swarm::peer_count(self : Swarm) -> Int32 {
  self.peers.length()
}

///|
pub fn Swarm::export_state_delta(self : Swarm, other : Swarm) -> Bytes {
  @doc.encode_delta(self.state.delta_since(other.state.state_vector()))
}

///|
pub fn Swarm::apply_state_delta(self : Swarm, wire : BytesView) -> Bool {
  let ops = @doc.decode_delta(wire) catch { _ => return false }
  self.state.apply_delta(ops)
  true
}

///|
pub fn Swarm::get_synced_addr(self : Swarm, peer : @id.PeerId) -> String? {
  match self.state.get(peer.to_base58()) {
    Some(@doc.DocValue::Str(s)) => Some(s)
    _ => None
  }
}
