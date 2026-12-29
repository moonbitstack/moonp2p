///|
/// Standard libp2p AutoNAT v1 protocol identifier.
pub let protocol_autonat : String = "/libp2p/autonat/1.0.0"

///|
/// AutoNAT v2 dial-request protocol identifier.
pub let protocol_autonat_v2_dial : String = "/libp2p/autonat/2/dial-request"

///|
/// AutoNAT v2 dial-back anti-amplification challenge protocol identifier.
pub let protocol_autonat_v2_back : String = "/libp2p/autonat/2/dial-back"

///|
/// Reachability status reported by `/libp2p/autonat/1.0.0`.
#derive(Eq, Debug)
pub(all) enum NatStatus {
  Unknown
  Public(@id.Multiaddr)
  Private
}

///|
/// AutoNAT v1 dial response message.
#derive(Eq, Debug)
pub(all) struct AutoNatResponse {
  status : NatStatus
  text : String
}

///|
/// Encode an AutoNAT v1 dial request containing candidate multiaddrs.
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
/// Decode an AutoNAT v1 dial request back into candidate multiaddrs.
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
/// Encode an AutoNAT v1 response (`0=Unknown`, `1=Public(addr)`, `2=Private`).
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
/// Decode an AutoNAT v1 response wire payload.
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
/// AutoNAT v2 dial request message for a single address + 64-bit random challenge nonce.
#derive(Eq, Debug)
pub(all) struct DialRequestV2 {
  addr : @id.Multiaddr
  nonce : UInt64
}

///|
/// AutoNAT v2 dial-back response echoing the 64-bit nonce to prove requester ownership.
#derive(Eq, Debug)
pub(all) struct DialBackV2 {
  nonce : UInt64
}

///|
/// Encode an AutoNAT v2 dial request using protobuf wire bytes.
pub fn DialRequestV2::encode(self : DialRequestV2) -> Bytes {
  let w = @wire.Writer::new()
  w.bytes_(1, self.addr.encode())
  w.fixed64(2, self.nonce)
  w.to_bytes()
}

///|
/// Decode an AutoNAT v2 dial request from protobuf wire bytes.
pub fn DialRequestV2::decode(raw : BytesView) -> DialRequestV2 raise SwarmError {
  let r = @wire.ViewReader::new(raw)
  let mut addr_bytes : Bytes = b""
  let mut nonce = 0UL
  while !r.eof() {
    let (field, wt) = r.read_tag() catch {
      _ => raise Malformed("bad autonat v2 tag")
    }
    match (field, wt) {
      (1, @wire.WireType::LengthDelimited) =>
        addr_bytes = r.read_bytes() catch {
          _ => raise Malformed("bad autonat v2 addr")
        }
      (2, @wire.WireType::Fixed64) =>
        nonce = r.read_fixed64() catch {
          _ => raise Malformed("bad autonat v2 nonce")
        }
      _ => r.skip(wt) catch { _ => raise Malformed("bad autonat v2 field") }
    }
  }
  let addr = @id.Multiaddr::decode(addr_bytes[:]) catch {
    _ => raise Malformed("invalid autonat v2 multiaddr")
  }
  { addr, nonce, }
}

///|
/// Encode an AutoNAT v2 dial-back message.
pub fn DialBackV2::encode(self : DialBackV2) -> Bytes {
  let w = @wire.Writer::new()
  w.fixed64(1, self.nonce)
  w.to_bytes()
}

///|
/// Decode an AutoNAT v2 dial-back message.
pub fn DialBackV2::decode(raw : BytesView) -> DialBackV2 raise SwarmError {
  let r = @wire.ViewReader::new(raw)
  let mut nonce = 0UL
  while !r.eof() {
    let (field, wt) = r.read_tag() catch {
      _ => raise Malformed("bad dial-back tag")
    }
    match (field, wt) {
      (1, @wire.WireType::Fixed64) =>
        nonce = r.read_fixed64() catch {
          _ => raise Malformed("bad dial-back nonce")
        }
      _ => r.skip(wt) catch { _ => raise Malformed("bad dial-back field") }
    }
  }
  { nonce, }
}

///|
/// Anti-amplification AutoNAT v2 challenge verifier.
/// No dial-back confirmation traffic is accepted unless the echoed 64-bit nonce matches.
pub struct AutoNatV2Verifier {
  pending : Map[String, UInt64]
}

///|
/// Create an empty AutoNAT v2 verifier.
pub fn AutoNatV2Verifier::new() -> AutoNatV2Verifier {
  { pending: Map([]), }
}

///|
/// Register a dial request challenge nonce for `peer`.
pub fn AutoNatV2Verifier::register(
  self : AutoNatV2Verifier,
  peer : @id.PeerId,
  req : DialRequestV2,
) -> Unit {
  self.pending[peer.to_base58()] = req.nonce
}

///|
/// Verify a `DialBackV2` nonce against the registered challenge; consumes the nonce on match.
pub fn AutoNatV2Verifier::verify_dial_back(
  self : AutoNatV2Verifier,
  peer : @id.PeerId,
  reply : DialBackV2,
) -> Bool {
  let key = peer.to_base58()
  match self.pending.get(key) {
    Some(expected) =>
      if expected == reply.nonce {
        self.pending.remove(key)
        true
      } else {
        false
      }
    None => false
  }
}
