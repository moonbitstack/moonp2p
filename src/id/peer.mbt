///|
/// Errors raised while decoding peer ids, multiaddrs, keys, or signed envelopes.
#derive(Eq, Debug)
pub(all) suberror IdError {
  InvalidPeerId(String)
  InvalidMultiaddr(String)
  CryptoFailed(String)
  InvalidEnvelope(String)
}

///|
pub impl @moonward.ErrorClassified for IdError with fn error_class(_self) {
  @moonward.ErrorClass::Refused
}

///|
/// Maximum raw byte length encoded inline with the Identity multihash (code 0x00).
pub let max_inline_key_len : Int32 = 42

///|
/// SHA-256 multihash peer identity (34 bytes) or inline identity multihash (<= 42 bytes).
#derive(Eq, Compare, Hash, Debug)
pub struct PeerId {
  multihash : Bytes
}

///|
/// Derive a PeerId from a protobuf-encoded PublicKey per the libp2p PeerID spec.
/// Keys up to 42 bytes use the Identity multihash (0x00); larger keys use SHA-256 (0x12 0x20).
pub fn PeerId::from_public_key_bytes(encoded : BytesView) -> PeerId {
  let buf = Buffer()
  if encoded.length() <= max_inline_key_len {
    buf.write_byte(b'\x00')
    @leb128.write(buf, encoded.length().to_uint64())
    buf.write_bytesview(encoded)
  } else {
    let digest = @sha2.hash(encoded, kind=@sha2.Kind::Sha256)
    buf.write_byte(b'\x12')
    buf.write_byte(b'\x20')
    buf.write_bytesview(digest[:])
  }
  { multihash: buf.to_bytes(), }
}

///|
/// Return whether this PeerId uses the inline Identity multihash.
pub fn PeerId::is_inline(self : PeerId) -> Bool {
  self.multihash.length() > 0 && self.multihash[0] == b'\x00'
}

///|
/// Encode the multihash as a base58btc string.
pub fn PeerId::to_base58(self : PeerId) -> String {
  @base58.encode(self.multihash[:])
}

///|
/// Decode a SHA-256 (34-byte) or inline Identity multihash from base58btc.
pub fn PeerId::from_base58(s : StringView) -> PeerId raise IdError {
  let raw = @base58.decode(s) catch {
    _ => raise InvalidPeerId("invalid base58 peer id")
  }
  PeerId::from_bytes(raw[:])
}

///|
/// Validate and wrap raw multihash bytes as a PeerId.
pub fn PeerId::from_bytes(raw : BytesView) -> PeerId raise IdError {
  if raw.length() < 2 {
    raise InvalidPeerId("multihash too short")
  }
  if raw[0] == b'\x12' && raw[1] == b'\x20' {
    if raw.length() != 34 {
      raise InvalidPeerId("expected 34-byte sha256 multihash")
    }
    return { multihash: raw.to_owned(), }
  }
  if raw[0] == b'\x00' {
    let (len_u, used) = @leb128.decode(raw, at=1) catch {
      _ => raise InvalidPeerId("bad inline identity length")
    }
    let len = len_u.to_int()
    if len > max_inline_key_len || 1 + used + len != raw.length() {
      raise InvalidPeerId("invalid inline identity multihash")
    }
    return { multihash: raw.to_owned(), }
  }
  raise InvalidPeerId("unsupported multihash code")
}

///|
/// Encode the PeerId as a CIDv1 (`libp2p-key`, codec 0x72) in base32lower multibase.
pub fn PeerId::to_cid_v1(self : PeerId) -> String {
  let buf = Buffer()
  buf.write_byte(b'\x01')
  buf.write_byte(b'\x72')
  buf.write_bytesview(self.multihash[:])
  @multibase.encode(buf.to_bytes()[:], base=@multibase.Base::Base32)
}

///|
/// Decode a PeerId from a CIDv1 (`libp2p-key`, codec 0x72) multibase string.
pub fn PeerId::from_cid_v1(s : StringView) -> PeerId raise IdError {
  let raw = @multibase.decode(s) catch {
    _ => raise InvalidPeerId("invalid cidv1 multibase")
  }
  if raw.length() < 4 || raw[0] != b'\x01' || raw[1] != b'\x72' {
    raise InvalidPeerId("expected cidv1 libp2p-key codec 0x72")
  }
  PeerId::from_bytes(raw[2:])
}

///|
/// Encode raw bytes as unpadded lowercase base32 (utility for CID/multihash).
pub fn encode_base32(raw : BytesView) -> String {
  @base32.encode(raw)
}

///|
/// Return the raw multihash bytes.
pub fn PeerId::bytes(self : PeerId) -> Bytes {
  self.multihash
}

///|
pub impl Show for PeerId with fn output(self, logger) {
  logger.write_string(self.to_base58())
}

///|
pub impl @json.ToJson for PeerId with fn to_json(self) {
  @json.Json::string(self.to_base58())
}

///|
pub impl @json.FromJson for PeerId with fn from_json(json, path) {
  match json {
    String(s) =>
      PeerId::from_base58(s[:]) catch {
        _ => raise @json.JsonDecodeError((path, "invalid PeerId"))
      }
    _ => raise @json.JsonDecodeError((path, "expected string for PeerId"))
  }
}
