///|
/// Domain string for libp2p PeerRecord signed envelopes (RFC 0002).
pub let peer_record_domain : String = "libp2p-peer-record"

///|
/// Multicodec payload type bytes for libp2p PeerRecord (0x03 0x01).
pub let peer_record_codec : Bytes = b"\x03\x01"

///|
/// Domain-separated cryptographic signed envelope (libp2p RFC 0002).
#derive(Eq, Debug)
pub struct SignedEnvelope {
  public_key : PublicKey
  payload_type : Bytes
  payload : Bytes
  signature : Bytes
}

///|
fn signing_input(
  domain : String,
  payload_type : BytesView,
  payload : BytesView,
) -> Bytes {
  let buf = Buffer()
  let db = @utf8.encode(domain)
  @leb128.write(buf, db.length().to_uint64())
  buf.write_bytesview(db[:])
  @leb128.write(buf, payload_type.length().to_uint64())
  buf.write_bytesview(payload_type)
  @leb128.write(buf, payload.length().to_uint64())
  buf.write_bytesview(payload)
  buf.to_bytes()
}

///|
/// Create and sign a domain-separated envelope with `keypair`.
pub fn SignedEnvelope::seal(
  keypair : Keypair,
  domain : String,
  payload_type : BytesView,
  payload : BytesView,
) -> SignedEnvelope {
  let input = signing_input(domain, payload_type, payload)
  let signature = keypair.sign(input[:])
  {
    public_key: keypair.public_key(),
    payload_type: payload_type.to_owned(),
    payload: payload.to_owned(),
    signature,
  }
}

///|
/// Verify the envelope signature for the expected `domain` and return the payload bytes.
pub fn SignedEnvelope::open(
  self : SignedEnvelope,
  domain : String,
  expected_type? : BytesView,
) -> Bytes raise IdError {
  match expected_type {
    Some(et) =>
      if self.payload_type[:] != et {
        raise InvalidEnvelope("payload type mismatch")
      }
    None => ()
  }
  let input = signing_input(domain, self.payload_type[:], self.payload[:])
  if !self.public_key.verify(input[:], self.signature[:]) {
    raise InvalidEnvelope("invalid envelope signature")
  }
  self.payload
}

///|
/// Encode the SignedEnvelope as protobuf wire bytes.
pub fn SignedEnvelope::encode(self : SignedEnvelope) -> Bytes {
  let w = @wire.Writer::new()
  w.bytes_(1, self.public_key.encode())
  w.bytes_(2, self.payload_type)
  w.bytes_(3, self.payload)
  w.bytes_(5, self.signature)
  w.to_bytes()
}

///|
/// Decode a SignedEnvelope from protobuf wire bytes.
pub fn SignedEnvelope::decode(raw : BytesView) -> SignedEnvelope raise IdError {
  let r = @wire.ViewReader::new(raw)
  let mut pk_bytes : Bytes = b""
  let mut payload_type : Bytes = b""
  let mut payload : Bytes = b""
  let mut signature : Bytes = b""
  while !r.eof() {
    let (field, wt) = r.read_tag() catch {
      _ => raise InvalidEnvelope("bad envelope tag")
    }
    match (field, wt) {
      (1, @wire.WireType::LengthDelimited) =>
        pk_bytes = r.read_bytes() catch {
          _ => raise InvalidEnvelope("bad envelope public_key")
        }
      (2, @wire.WireType::LengthDelimited) =>
        payload_type = r.read_bytes() catch {
          _ => raise InvalidEnvelope("bad envelope payload_type")
        }
      (3, @wire.WireType::LengthDelimited) =>
        payload = r.read_bytes() catch {
          _ => raise InvalidEnvelope("bad envelope payload")
        }
      (5, @wire.WireType::LengthDelimited) =>
        signature = r.read_bytes() catch {
          _ => raise InvalidEnvelope("bad envelope signature")
        }
      _ => r.skip(wt) catch { _ => raise InvalidEnvelope("bad envelope field") }
    }
  }
  let public_key = PublicKey::decode(pk_bytes[:])
  { public_key, payload_type, payload, signature, }
}

///|
/// Certified routing record binding a PeerId, monotonic sequence number, and listen addresses.
#derive(Eq, Debug)
pub(all) struct PeerRecord {
  peer_id : PeerId
  seq : UInt64
  addresses : Array[Multiaddr]
}

///|
/// Return true when `self` has a strictly greater sequence number than `other`.
pub fn PeerRecord::is_newer_than(self : PeerRecord, other : PeerRecord) -> Bool {
  self.seq > other.seq
}

///|
/// Encode the PeerRecord as protobuf wire bytes.
pub fn PeerRecord::encode(self : PeerRecord) -> Bytes {
  let w = @wire.Writer::new()
  w.bytes_(1, self.peer_id.bytes())
  w.uint64(2, self.seq)
  for addr in self.addresses {
    let aw = @wire.Writer::new()
    aw.bytes_(1, addr.encode())
    w.bytes_(3, aw.to_bytes())
  }
  w.to_bytes()
}

///|
/// Decode a PeerRecord from protobuf wire bytes.
pub fn PeerRecord::decode(raw : BytesView) -> PeerRecord raise IdError {
  let r = @wire.ViewReader::new(raw)
  let mut pid_bytes : Bytes = b""
  let mut seq = 0UL
  let addresses : Array[Multiaddr] = []
  while !r.eof() {
    let (field, wt) = r.read_tag() catch {
      _ => raise InvalidEnvelope("bad peer record tag")
    }
    match (field, wt) {
      (1, @wire.WireType::LengthDelimited) =>
        pid_bytes = r.read_bytes() catch {
          _ => raise InvalidEnvelope("bad peer record peer_id")
        }
      (2, @wire.WireType::Varint) =>
        seq = r.read_uint64() catch {
          _ => raise InvalidEnvelope("bad peer record seq")
        }
      (3, @wire.WireType::LengthDelimited) => {
        let addr_info = r.read_bytes() catch {
          _ => raise InvalidEnvelope("bad peer record addr info")
        }
        let ar = @wire.ViewReader::new(addr_info[:])
        while !ar.eof() {
          let (af, awt) = ar.read_tag() catch {
            _ => raise InvalidEnvelope("bad addr info tag")
          }
          match (af, awt) {
            (1, @wire.WireType::LengthDelimited) => {
              let ab = ar.read_bytes() catch {
                _ => raise InvalidEnvelope("bad addr bytes")
              }
              addresses.push(Multiaddr::decode(ab[:]))
            }
            _ =>
              ar.skip(awt) catch {
                _ => raise InvalidEnvelope("bad addr info field")
              }
          }
        }
      }
      _ =>
        r.skip(wt) catch {
          _ => raise InvalidEnvelope("bad peer record field")
        }
    }
  }
  let peer_id = PeerId::from_bytes(pid_bytes[:])
  { peer_id, seq, addresses, }
}

///|
/// Seal this PeerRecord inside a domain-separated SignedEnvelope.
pub fn PeerRecord::to_envelope(
  self : PeerRecord,
  keypair : Keypair,
) -> SignedEnvelope {
  SignedEnvelope::seal(
    keypair,
    peer_record_domain,
    peer_record_codec[:],
    self.encode()[:],
  )
}

///|
/// Open and verify a SignedEnvelope containing a PeerRecord, confirming signer matches PeerId.
pub fn PeerRecord::from_envelope(
  env : SignedEnvelope,
  inline~ : Bool = false,
) -> PeerRecord raise IdError {
  let payload = env.open(peer_record_domain, expected_type=peer_record_codec[:])
  let rec = PeerRecord::decode(payload[:])
  let signer_pid = env.public_key.peer_id(inline~)
  let signer_inline = env.public_key.peer_id(inline=true)
  if rec.peer_id != signer_pid && rec.peer_id != signer_inline {
    raise InvalidEnvelope("peer record signer mismatch")
  }
  rec
}
