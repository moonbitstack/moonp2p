///|
/// Errors from Yamux framing and Noise session handling.
#derive(Eq, Debug)
pub(all) suberror MuxError {
  InvalidFrame(String)
  NoiseError(String)
}

///|
/// Yamux frame types.
#derive(Eq, Debug)
pub(all) enum YamuxType {
  Data
  WindowUpdate
  Ping
  GoAway
}

///|
/// Yamux v0 frame with a 12-byte header and payload.
#derive(Eq, Debug)
pub(all) struct YamuxFrame {
  version : Int32
  frame_type : YamuxType
  flags : Int32
  stream_id : UInt32
  payload : Bytes
}

///|
/// Encode a Yamux frame into binary wire bytes.
pub fn encode_yamux(frame : YamuxFrame) -> Bytes {
  let buf = Buffer()
  buf.write_byte(frame.version.to_byte())
  let tbyte : Byte = match frame.frame_type {
    Data => b'\x00'
    WindowUpdate => b'\x01'
    Ping => b'\x02'
    GoAway => b'\x03'
  }
  buf.write_byte(tbyte)
  @fixed.write_u16(buf, frame.flags, order=@fixed.Order::Big)
  @fixed.write_u32(buf, frame.stream_id, order=@fixed.Order::Big)
  @fixed.write_u32(
    buf,
    frame.payload.length().reinterpret_as_uint(),
    order=@fixed.Order::Big,
  )
  buf.write_bytesview(frame.payload[:])
  buf.to_bytes()
}

///|
/// Decode and validate a Yamux frame from bytes.
pub fn decode_yamux(bs : BytesView) -> YamuxFrame raise MuxError {
  if bs.length() < 12 {
    raise InvalidFrame("yamux header < 12 bytes")
  }
  let version = bs[0].to_int()
  let frame_type = match bs[1] {
    b'\x00' => YamuxType::Data
    b'\x01' => YamuxType::WindowUpdate
    b'\x02' => YamuxType::Ping
    b'\x03' => YamuxType::GoAway
    _ => raise InvalidFrame("unknown yamux frame type")
  }
  let flags = @fixed.read_u16(bs, at=2, order=@fixed.Order::Big).unwrap_or(0)
  let stream_id = @fixed.read_u32(bs, at=4, order=@fixed.Order::Big).unwrap_or(
    0U,
  )
  let len = @fixed.read_u32(bs, at=8, order=@fixed.Order::Big)
    .unwrap_or(0U)
    .reinterpret_as_int()
  if len < 0 || 12 + len > bs.length() {
    raise InvalidFrame("yamux payload truncated")
  }
  {
    version,
    frame_type,
    flags,
    stream_id,
    payload: bs[12:12 + len].to_owned(),
  }
}

///|
/// ChaCha20-Poly1305 session keyed by an X25519 shared secret.
pub struct NoiseSession {
  cipher : @chachapoly.ChaChaPoly
  mut tx_nonce : UInt64
  mut rx_nonce : UInt64
}

///|
fn make_nonce(counter : UInt64) -> Bytes {
  let buf = Buffer()
  buf.write_byte(b'\x00')
  buf.write_byte(b'\x00')
  buf.write_byte(b'\x00')
  buf.write_byte(b'\x00')
  @fixed.write_u64(buf, counter, order=@fixed.Order::Little)
  buf.to_bytes()
}

///|
/// Derive a Noise XX session from a local private and remote public X25519 key.
pub fn NoiseSession::handshake_xx(
  local_ephemeral_priv : BytesView,
  remote_ephemeral_pub : BytesView,
) -> NoiseSession raise MuxError {
  let shared = @x25519.shared(local_ephemeral_priv, remote_ephemeral_pub) catch {
    _ => raise NoiseError("x25519 shared secret failed")
  }
  let key = @sha2.hash(shared[:], kind=@sha2.Kind::Sha256)
  let cipher = @chachapoly.ChaChaPoly::new(key[:]) catch {
    _ => raise NoiseError("chachapoly key init failed")
  }
  { cipher, tx_nonce: 0UL, rx_nonce: 0UL, }
}

///|
/// Encrypt a plaintext with the next outgoing nonce.
pub fn NoiseSession::encrypt(self : NoiseSession, plain : BytesView) -> Bytes {
  let nonce = make_nonce(self.tx_nonce)
  self.tx_nonce = self.tx_nonce + 1UL
  self.cipher.seal(nonce=nonce[:], plain~)
}

///|
/// Decrypt a ciphertext with the next incoming nonce.
pub fn NoiseSession::decrypt(
  self : NoiseSession,
  cipher_bytes : BytesView,
) -> Bytes raise MuxError {
  let nonce = make_nonce(self.rx_nonce)
  self.rx_nonce = self.rx_nonce + 1UL
  self.cipher.open(nonce=nonce[:], cipher=cipher_bytes) catch {
    _ => raise NoiseError("chachapoly decrypt failed")
  }
}

///|
/// Derive the X25519 public key of a 32-byte private key.
pub fn x25519_public(priv_bytes : BytesView) -> Bytes raise MuxError {
  @x25519.public(priv_bytes) catch {
    _ => raise NoiseError("x25519 public key failed")
  }
}
