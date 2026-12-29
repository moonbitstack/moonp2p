///|
/// ChaCha20-Poly1305 session keyed by an X25519 shared secret or Noise XX split keys.
pub struct NoiseSession {
  tx_cipher : @chachapoly.ChaChaPoly
  rx_cipher : @chachapoly.ChaChaPoly
  mut tx_nonce : UInt64
  mut rx_nonce : UInt64
  remote_peer : @id.PeerId?
  remote_certhashes : Array[Bytes]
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
fn hkdf_pair(ck : BytesView, ikm : BytesView) -> (Bytes, Bytes) {
  let out = @hkdf.key(
    ikm,
    fn() { @sha2.Hasher::new(kind=@sha2.Kind::Sha256) },
    salt=ck,
    len=64,
  )
  (out[0:32].to_owned(), out[32:64].to_owned())
}

///|
/// Derive a symmetric Noise session directly from local private and remote public X25519 keys.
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
  {
    tx_cipher: cipher,
    rx_cipher: cipher,
    tx_nonce: 0UL,
    rx_nonce: 0UL,
    remote_peer: None,
    remote_certhashes: [],
  }
}

///|
/// Encrypt a plaintext with the next outgoing nonce.
pub fn NoiseSession::encrypt(self : NoiseSession, plain : BytesView) -> Bytes {
  let nonce = make_nonce(self.tx_nonce)
  self.tx_nonce = self.tx_nonce + 1UL
  self.tx_cipher.seal(nonce=nonce[:], plain~)
}

///|
/// Decrypt a ciphertext with the next incoming nonce.
pub fn NoiseSession::decrypt(
  self : NoiseSession,
  cipher_bytes : BytesView,
) -> Bytes raise MuxError {
  let nonce = make_nonce(self.rx_nonce)
  self.rx_nonce = self.rx_nonce + 1UL
  self.rx_cipher.open(nonce=nonce[:], cipher=cipher_bytes) catch {
    _ => raise NoiseError("chachapoly decrypt failed")
  }
}

///|
/// Authenticated remote PeerId established by the 3-message Noise XX handshake.
pub fn NoiseSession::remote_peer(self : NoiseSession) -> @id.PeerId? {
  self.remote_peer
}

///|
/// Optional WebTransport certhashes exchanged inside the peer's Noise payload.
pub fn NoiseSession::remote_certhashes(self : NoiseSession) -> Array[Bytes] {
  self.remote_certhashes
}

///|
/// Full 3-message interactive `Noise_XX_25519_ChaChaPoly_SHA256` handshake state machine.
pub struct NoiseHandshake {
  initiator : Bool
  identity : @id.Keypair
  e_priv : Bytes
  e_pub : Bytes
  s_priv : Bytes
  s_pub : Bytes
  certhashes : Array[Bytes]
  mut ck : Bytes
  mut h : Bytes
  mut re_pub : Bytes
  mut rs_pub : Bytes
  mut k_bytes : Bytes?
}

///|
fn mix_hash(h : BytesView, data : BytesView) -> Bytes {
  let buf = Buffer()
  buf.write_bytesview(h)
  buf.write_bytesview(data)
  @sha2.hash(buf.to_bytes()[:], kind=@sha2.Kind::Sha256)
}

///|
/// Create a new Noise XX handshake participant with explicit deterministic key seeds.
pub fn NoiseHandshake::new(
  initiator : Bool,
  identity : @id.Keypair,
  ephemeral_priv : BytesView,
  static_priv : BytesView,
  certhashes~ : Array[Bytes] = [],
) -> NoiseHandshake raise MuxError {
  let e_pub = x25519_public(ephemeral_priv)
  let s_pub = x25519_public(static_priv)
  let init_h = @sha2.hash(
    @utf8.encode(noise_protocol_name)[:],
    kind=@sha2.Kind::Sha256,
  )
  {
    initiator,
    identity,
    e_priv: ephemeral_priv.to_owned(),
    e_pub,
    s_priv: static_priv.to_owned(),
    s_pub,
    certhashes,
    ck: init_h,
    h: init_h,
    re_pub: b"",
    rs_pub: b"",
    k_bytes: None,
  }
}

///|
fn NoiseHandshake::mix_key(self : NoiseHandshake, ikm : BytesView) -> Unit {
  let (ck, k) = hkdf_pair(self.ck[:], ikm)
  self.ck = ck
  self.k_bytes = Some(k)
}

///|
fn NoiseHandshake::encrypt_and_hash(
  self : NoiseHandshake,
  plain : BytesView,
) -> Bytes raise MuxError {
  let k = match self.k_bytes {
    Some(kb) => kb
    None => raise NoiseError("missing handshake key")
  }
  let c = @chachapoly.ChaChaPoly::new(k[:]) catch {
    _ => raise NoiseError("chachapoly init failed")
  }
  let ct = c.seal(nonce=make_nonce(0UL)[:], plain~, aad=self.h[:])
  self.h = mix_hash(self.h[:], ct[:])
  ct
}

///|
fn NoiseHandshake::decrypt_and_hash(
  self : NoiseHandshake,
  ct : BytesView,
) -> Bytes raise MuxError {
  let k = match self.k_bytes {
    Some(kb) => kb
    None => raise NoiseError("missing handshake key")
  }
  let c = @chachapoly.ChaChaPoly::new(k[:]) catch {
    _ => raise NoiseError("chachapoly init failed")
  }
  let pt = c.open(nonce=make_nonce(0UL)[:], cipher=ct, aad=self.h[:]) catch {
    _ => raise NoiseError("handshake decrypt failed")
  }
  self.h = mix_hash(self.h[:], ct)
  pt
}

///|
fn NoiseHandshake::split(
  self : NoiseHandshake,
  remote_peer : @id.PeerId,
  remote_certhashes : Array[Bytes],
) -> NoiseSession raise MuxError {
  let (k1, k2) = hkdf_pair(self.ck[:], b""[:])
  let (tx_k, rx_k) = if self.initiator { (k1, k2) } else { (k2, k1) }
  let tx_cipher = @chachapoly.ChaChaPoly::new(tx_k[:]) catch {
    _ => raise NoiseError("tx cipher init failed")
  }
  let rx_cipher = @chachapoly.ChaChaPoly::new(rx_k[:]) catch {
    _ => raise NoiseError("rx cipher init failed")
  }
  {
    tx_cipher,
    rx_cipher,
    tx_nonce: 0UL,
    rx_nonce: 0UL,
    remote_peer: Some(remote_peer),
    remote_certhashes,
  }
}

///|
/// Initiator message 1: `-> e`.
pub fn NoiseHandshake::write_msg1(self : NoiseHandshake) -> Bytes {
  self.h = mix_hash(self.h[:], self.e_pub[:])
  self.e_pub
}

///|
/// Responder reads message 1 (`-> e`) and writes message 2 (`<- e, ee, s, es + payload`).
pub fn NoiseHandshake::read_msg1_write_msg2(
  self : NoiseHandshake,
  msg1 : BytesView,
) -> Bytes raise MuxError {
  if msg1.length() != 32 {
    raise NoiseError("noise msg1 must be 32 bytes")
  }
  self.re_pub = msg1.to_owned()
  self.h = mix_hash(self.h[:], msg1)
  let out = Buffer()
  self.h = mix_hash(self.h[:], self.e_pub[:])
  out.write_bytesview(self.e_pub[:])
  let ee = @x25519.shared(self.e_priv[:], self.re_pub[:]) catch {
    _ => raise NoiseError("dh ee failed")
  }
  self.mix_key(ee[:])
  let enc_s = self.encrypt_and_hash(self.s_pub[:])
  out.write_bytesview(enc_s[:])
  let es = @x25519.shared(self.s_priv[:], self.re_pub[:]) catch {
    _ => raise NoiseError("dh es failed")
  }
  self.mix_key(es[:])
  let payload = NoisePayload::sign(
    self.identity,
    self.s_pub[:],
    certhashes=self.certhashes,
  )
  let enc_p = self.encrypt_and_hash(payload.encode()[:])
  out.write_bytesview(enc_p[:])
  out.to_bytes()
}

///|
/// Initiator reads message 2 (`<- e, ee, s, es + payload`), verifies peer identity,
/// and writes message 3 (`-> s, se + payload`), returning `(msg3, session)`.
pub fn NoiseHandshake::read_msg2_write_msg3(
  self : NoiseHandshake,
  msg2 : BytesView,
) -> (Bytes, NoiseSession) raise MuxError {
  if msg2.length() < 32 + 48 {
    raise NoiseError("noise msg2 too short")
  }
  self.re_pub = msg2[0:32].to_owned()
  self.h = mix_hash(self.h[:], self.re_pub[:])
  let ee = @x25519.shared(self.e_priv[:], self.re_pub[:]) catch {
    _ => raise NoiseError("dh ee failed")
  }
  self.mix_key(ee[:])
  self.rs_pub = self.decrypt_and_hash(msg2[32:80])
  let es = @x25519.shared(self.e_priv[:], self.rs_pub[:]) catch {
    _ => raise NoiseError("dh es failed")
  }
  self.mix_key(es[:])
  let remote_bytes = self.decrypt_and_hash(msg2[80:])
  let remote_payload = NoisePayload::decode(remote_bytes[:])
  if !remote_payload.verify(self.rs_pub[:]) {
    raise NoiseError("remote identity signature invalid in msg2")
  }
  let enc_s = self.encrypt_and_hash(self.s_pub[:])
  let se = @x25519.shared(self.s_priv[:], self.re_pub[:]) catch {
    _ => raise NoiseError("dh se failed")
  }
  self.mix_key(se[:])
  let my_payload = NoisePayload::sign(
    self.identity,
    self.s_pub[:],
    certhashes=self.certhashes,
  )
  let enc_p = self.encrypt_and_hash(my_payload.encode()[:])
  let out = Buffer()
  out.write_bytesview(enc_s[:])
  out.write_bytesview(enc_p[:])
  let sess = self.split(
    remote_payload.identity_key.peer_id(),
    remote_payload.certhashes,
  )
  (out.to_bytes(), sess)
}

///|
/// Responder reads message 3 (`-> s, se + payload`), verifies peer identity, and returns the session.
pub fn NoiseHandshake::read_msg3(
  self : NoiseHandshake,
  msg3 : BytesView,
) -> NoiseSession raise MuxError {
  if msg3.length() < 48 {
    raise NoiseError("noise msg3 too short")
  }
  self.rs_pub = self.decrypt_and_hash(msg3[0:48])
  let se = @x25519.shared(self.e_priv[:], self.rs_pub[:]) catch {
    _ => raise NoiseError("dh se failed")
  }
  self.mix_key(se[:])
  let remote_bytes = self.decrypt_and_hash(msg3[48:])
  let remote_payload = NoisePayload::decode(remote_bytes[:])
  if !remote_payload.verify(self.rs_pub[:]) {
    raise NoiseError("remote identity signature invalid in msg3")
  }
  self.split(remote_payload.identity_key.peer_id(), remote_payload.certhashes)
}

///|
/// Derive the X25519 public key of a 32-byte private key.
pub fn x25519_public(priv_bytes : BytesView) -> Bytes raise MuxError {
  @x25519.public(priv_bytes) catch {
    _ => raise NoiseError("x25519 public key failed")
  }
}
