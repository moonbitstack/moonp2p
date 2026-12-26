///|
/// Standard libp2p Identify protocol identifier.
pub let protocol_identify : String = "/ipfs/id/1.0.0"

///|
/// Standard libp2p Ping protocol identifier.
pub let protocol_ping : String = "/ipfs/ping/1.0.0"

///|
/// Standard libp2p AutoNAT protocol identifier.
pub let protocol_autonat : String = "/libp2p/autonat/1.0.0"

///|
/// Errors raised while decoding Swarm control protocols (Identify, Ping, AutoNAT).
#derive(Eq, Debug)
pub(all) suberror SwarmError {
  Malformed(String)
  InvalidPingLength(Int32)
}

///|
/// Transport families a Swarm can dial.
#derive(Eq, Debug)
pub(all) enum TransportKind {
  Tcp
  Quic
  WebRtc
}

///|
/// Identify payload reported by a remote peer (`/ipfs/id/1.0.0`).
#derive(Eq, Debug)
pub(all) struct IdentifyInfo {
  protocol_version : String
  agent_version : String
  listen_addrs : Array[@id.Multiaddr]
  protocols : Array[String]
}

///|
fn write_pb_bytes(buf : Buffer, tag : UInt64, data : BytesView) -> Unit {
  @leb128.write(buf, tag)
  @leb128.write(buf, data.length().to_uint64())
  buf.write_bytesview(data)
}

///|
/// Encode an `IdentifyInfo` payload using canonical libp2p protobuf wire field tags
/// (2 = listenAddrs, 3 = protocols, 5 = protocolVersion, 6 = agentVersion).
pub fn IdentifyInfo::encode(self : IdentifyInfo) -> Bytes {
  let buf = Buffer()
  if self.protocol_version.length() > 0 {
    write_pb_bytes(buf, 0x2aUL, @utf8.encode(self.protocol_version)[:])
  }
  if self.agent_version.length() > 0 {
    write_pb_bytes(buf, 0x32UL, @utf8.encode(self.agent_version)[:])
  }
  for addr in self.listen_addrs {
    write_pb_bytes(buf, 0x12UL, addr.encode()[:])
  }
  for proto in self.protocols {
    write_pb_bytes(buf, 0x1aUL, @utf8.encode(proto)[:])
  }
  buf.to_bytes()
}

///|
/// Decode a libp2p `/ipfs/id/1.0.0` Identify protobuf payload.
pub fn IdentifyInfo::decode(wire : BytesView) -> IdentifyInfo raise SwarmError {
  let mut protocol_version = ""
  let mut agent_version = ""
  let listen_addrs : Array[@id.Multiaddr] = []
  let protocols : Array[String] = []
  let mut pos = 0
  while pos < wire.length() {
    let (tag, tu) = @leb128.decode(wire, at=pos) catch {
      _ => raise Malformed("bad identify tag")
    }
    pos = pos + tu
    let wire_type = tag & 0x7UL
    if wire_type != 2UL {
      raise Malformed("unsupported identify wire type")
    }
    let (len_u, lu) = @leb128.decode(wire, at=pos) catch {
      _ => raise Malformed("bad identify field length")
    }
    pos = pos + lu
    let flen = len_u.to_int()
    if pos + flen > wire.length() {
      raise Malformed("truncated identify field")
    }
    let slice = wire[pos:pos + flen]
    pos = pos + flen
    match tag >> 3 {
      2UL => {
        let ma = @id.Multiaddr::decode(slice) catch {
          _ => raise Malformed("bad identify multiaddr")
        }
        listen_addrs.push(ma)
      }
      3UL => {
        let p = @utf8.decode(slice) catch {
          _ => raise Malformed("bad identify protocol utf8")
        }
        protocols.push(p)
      }
      5UL =>
        protocol_version = @utf8.decode(slice) catch {
          _ => raise Malformed("bad protocol_version utf8")
        }
      6UL =>
        agent_version = @utf8.decode(slice) catch {
          _ => raise Malformed("bad agent_version utf8")
        }
      _ => ()
    }
  }
  { protocol_version, agent_version, listen_addrs, protocols, }
}

///|
/// Validate and clone a 32-byte `/ipfs/ping/1.0.0` ping payload.
pub fn ping_payload(bytes : BytesView) -> Bytes raise SwarmError {
  if bytes.length() != 32 {
    raise InvalidPingLength(bytes.length())
  }
  bytes.to_owned()
}

///|
/// Verify that a remote peer echoed the exact 32-byte `/ipfs/ping/1.0.0` payload.
pub fn verify_ping(sent : BytesView, echoed : BytesView) -> Bool {
  if sent.length() != 32 || echoed.length() != 32 {
    return false
  }
  for i = 0; i < 32; i = i + 1 {
    if sent[i] != echoed[i] {
      return false
    }
  }
  true
}

///|
/// Reachability status reported by `/libp2p/autonat/1.0.0`.
#derive(Eq, Debug)
pub(all) enum NatStatus {
  Unknown
  Public(@id.Multiaddr)
  Private
}

///|
/// AutoNAT dial response message.
#derive(Eq, Debug)
pub(all) struct AutoNatResponse {
  status : NatStatus
  text : String
}

///|
/// Encode an AutoNAT dial request containing candidate multiaddrs.
pub fn encode_autonat_dial(addrs : Array[@id.Multiaddr]) -> Bytes {
  let buf = Buffer()
  @leb128.write(buf, addrs.length().to_uint64())
  for addr in addrs {
    let raw = addr.encode()
    @leb128.write(buf, raw.length().to_uint64())
    buf.write_bytesview(raw[:])
  }
  buf.to_bytes()
}

///|
/// Decode an AutoNAT dial request back into candidate multiaddrs.
pub fn decode_autonat_dial(
  wire : BytesView,
) -> Array[@id.Multiaddr] raise SwarmError {
  let (count_u, cu) = @leb128.decode(wire, at=0) catch {
    _ => raise Malformed("bad autonat addr count")
  }
  let mut pos = cu
  let count = count_u.to_int()
  let out : Array[@id.Multiaddr] = []
  for _i = 0; _i < count; _i = _i + 1 {
    let (len_u, lu) = @leb128.decode(wire, at=pos) catch {
      _ => raise Malformed("bad autonat addr length")
    }
    pos = pos + lu
    let flen = len_u.to_int()
    if pos + flen > wire.length() {
      raise Malformed("truncated autonat multiaddr")
    }
    let ma = @id.Multiaddr::decode(wire[pos:pos + flen]) catch {
      _ => raise Malformed("bad autonat multiaddr")
    }
    out.push(ma)
    pos = pos + flen
  }
  out
}

///|
/// Encode an AutoNAT response (`0=Unknown`, `1=Public(addr)`, `2=Private`).
pub fn encode_autonat_response(resp : AutoNatResponse) -> Bytes {
  let buf = Buffer()
  match resp.status {
    Unknown => buf.write_byte(b'\x00')
    Public(addr) => {
      buf.write_byte(b'\x01')
      let raw = addr.encode()
      @leb128.write(buf, raw.length().to_uint64())
      buf.write_bytesview(raw[:])
    }
    Private => buf.write_byte(b'\x02')
  }
  let tb = @utf8.encode(resp.text)
  @leb128.write(buf, tb.length().to_uint64())
  buf.write_bytesview(tb[:])
  buf.to_bytes()
}

///|
/// Decode an AutoNAT response wire payload.
pub fn decode_autonat_response(
  wire : BytesView,
) -> AutoNatResponse raise SwarmError {
  if wire.length() == 0 {
    raise Malformed("empty autonat response")
  }
  let tag = wire[0]
  let mut pos = 1
  let status = match tag {
    b'\x00' => NatStatus::Unknown
    b'\x01' => {
      let (alen_u, au) = @leb128.decode(wire, at=pos) catch {
        _ => raise Malformed("bad autonat public addr length")
      }
      pos = pos + au
      let alen = alen_u.to_int()
      if pos + alen > wire.length() {
        raise Malformed("truncated autonat public addr")
      }
      let ma = @id.Multiaddr::decode(wire[pos:pos + alen]) catch {
        _ => raise Malformed("bad autonat public multiaddr")
      }
      pos = pos + alen
      NatStatus::Public(ma)
    }
    b'\x02' => NatStatus::Private
    _ => raise Malformed("unknown autonat status tag")
  }
  let (tlen_u, tu) = @leb128.decode(wire, at=pos) catch {
    _ => raise Malformed("bad autonat text length")
  }
  pos = pos + tu
  let tlen = tlen_u.to_int()
  if pos + tlen > wire.length() {
    raise Malformed("truncated autonat text")
  }
  let text = @utf8.decode(wire[pos:pos + tlen]) catch {
    _ => raise Malformed("bad autonat text utf8")
  }
  { status, text, }
}

///|
/// A dialable transport implementation.
pub(open) trait Transport {
  fn kind(Self) -> TransportKind
  fn can_dial(Self, @id.Multiaddr) -> Bool
}

///|
/// Peer connection manager, transport selector, and CRDT-synced address book.
pub struct Swarm {
  local_id : @id.PeerId
  peers : Map[String, Array[@id.Multiaddr]]
  state : @doc.DocCrdt
  transports : Array[&Transport]
}

///|
/// Create a Swarm for the local PeerId.
pub fn Swarm::new(local_id : @id.PeerId) -> Swarm {
  let rep = local_id.to_base58()
  { local_id, peers: Map([]), state: @mooncrdt.doc(rep), transports: [], }
}

///|
/// Register a dialable transport on this Swarm.
pub fn Swarm::register_transport(self : Swarm, transport : &Transport) -> Unit {
  self.transports.push(transport)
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
