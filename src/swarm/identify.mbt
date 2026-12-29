///|
/// Standard libp2p Identify protocol identifier.
pub let protocol_identify : String = "/ipfs/id/1.0.0"

///|
/// Standard libp2p Identify Push protocol identifier.
pub let protocol_identify_push : String = "/ipfs/id/push/1.0.0"

///|
/// Standard libp2p Ping protocol identifier.
pub let protocol_ping : String = "/ipfs/ping/1.0.0"

///|
/// Identify payload reported by a remote peer (`/ipfs/id/1.0.0` and `/ipfs/id/push/1.0.0`).
#derive(Eq, Debug)
pub(all) struct IdentifyInfo {
  protocol_version : String
  agent_version : String
  listen_addrs : Array[@id.Multiaddr]
  protocols : Array[String]
}

///|
/// Encode an `IdentifyInfo` payload using canonical libp2p protobuf wire field tags
/// (2 = listenAddrs, 3 = protocols, 5 = protocolVersion, 6 = agentVersion).
pub fn IdentifyInfo::encode(self : IdentifyInfo) -> Bytes {
  let w = @wire.Writer::new()
  if self.protocol_version.length() > 0 {
    w.string_(5, self.protocol_version)
  }
  if self.agent_version.length() > 0 {
    w.string_(6, self.agent_version)
  }
  for addr in self.listen_addrs {
    w.bytes_(2, addr.encode())
  }
  for proto in self.protocols {
    w.string_(3, proto)
  }
  w.to_bytes()
}

///|
/// Decode a libp2p `/ipfs/id/1.0.0` Identify protobuf payload.
pub fn IdentifyInfo::decode(wire : BytesView) -> IdentifyInfo raise SwarmError {
  let mut protocol_version = ""
  let mut agent_version = ""
  let listen_addrs : Array[@id.Multiaddr] = []
  let protocols : Array[String] = []
  let r = @wire.ViewReader::new(wire)
  while !r.eof() {
    let (field, wt) = r.read_tag() catch {
      _ => raise Malformed("bad identify tag")
    }
    if wt != @wire.WireType::LengthDelimited {
      raise Malformed("unsupported identify wire type")
    }
    let slice = r.read_bytes() catch {
      _ => raise Malformed("bad identify field bytes")
    }
    match field {
      2 => {
        let ma = @id.Multiaddr::decode(slice[:]) catch {
          _ => raise Malformed("bad identify multiaddr")
        }
        listen_addrs.push(ma)
      }
      3 => {
        let p = @utf8.decode(slice[:]) catch {
          _ => raise Malformed("bad identify protocol utf8")
        }
        protocols.push(p)
      }
      5 =>
        protocol_version = @utf8.decode(slice[:]) catch {
          _ => raise Malformed("bad protocol_version utf8")
        }
      6 =>
        agent_version = @utf8.decode(slice[:]) catch {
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
/// Build an `/ipfs/id/push/1.0.0` update payload from updated node info.
pub fn encode_identify_push(info : IdentifyInfo) -> Bytes {
  info.encode()
}

///|
/// Decode an `/ipfs/id/push/1.0.0` update payload.
pub fn decode_identify_push(wire : BytesView) -> IdentifyInfo raise SwarmError {
  IdentifyInfo::decode(wire)
}
