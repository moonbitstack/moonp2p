///|
/// Supported libp2p key algorithms (matches libp2p crypto protobuf KeyType enum).
#derive(Eq, Compare, Hash, Debug)
pub(all) enum KeyType {
  Rsa
  Ed25519
  Secp256k1
  EcdsaP256
}

///|
fn KeyType::code(self : KeyType) -> Int32 {
  match self {
    Rsa => 0
    Ed25519 => 1
    Secp256k1 => 2
    EcdsaP256 => 3
  }
}

///|
fn KeyType::from_code(code : Int32) -> KeyType raise IdError {
  match code {
    0 => KeyType::Rsa
    1 => KeyType::Ed25519
    2 => KeyType::Secp256k1
    3 => KeyType::EcdsaP256
    _ => raise CryptoFailed("unknown libp2p key type")
  }
}

///|
/// Algorithm-tagged libp2p public key.
#derive(Eq, Debug)
pub struct PublicKey {
  kind : KeyType
  data : Bytes
}

///|
/// Encode the public key as a libp2p crypto.PublicKey protobuf message.
pub fn PublicKey::encode(self : PublicKey) -> Bytes {
  let w = @wire.Writer::new()
  w.enum_(1, self.kind.code())
  w.bytes_(2, self.data)
  w.to_bytes()
}

///|
/// Decode a libp2p crypto.PublicKey protobuf message.
pub fn PublicKey::decode(raw : BytesView) -> PublicKey raise IdError {
  let r = @wire.ViewReader::new(raw)
  let mut kind : KeyType? = None
  let mut data : Bytes = b""
  while !r.eof() {
    let (field, wt) = r.read_tag() catch {
      _ => raise CryptoFailed("bad public key tag")
    }
    match (field, wt) {
      (1, @wire.WireType::Varint) => {
        let v = r.read_int32() catch {
          _ => raise CryptoFailed("bad key type varint")
        }
        kind = Some(KeyType::from_code(v))
      }
      (2, @wire.WireType::LengthDelimited) =>
        data = r.read_bytes() catch {
          _ => raise CryptoFailed("bad key data bytes")
        }
      _ => r.skip(wt) catch { _ => raise CryptoFailed("bad key field") }
    }
  }
  match kind {
    Some(k) => { kind: k, data, }
    None => raise CryptoFailed("missing key type field")
  }
}

///|
/// Derive the libp2p PeerId from this public key.
/// For Ed25519 keys this preserves the 34-byte SHA-256 multihash when `inline=false`,
/// or uses the Identity multihash per spec when `inline=true` (default false for Ed25519 compatibility).
pub fn PublicKey::peer_id(self : PublicKey, inline~ : Bool = false) -> PeerId {
  match (self.kind, inline) {
    (Ed25519, false) => {
      let digest = @sha2.hash(self.data[:], kind=@sha2.Kind::Sha256)
      let buf = Buffer()
      buf.write_byte(b'\x12')
      buf.write_byte(b'\x20')
      buf.write_bytesview(digest[:])
      { multihash: buf.to_bytes(), }
    }
    _ => PeerId::from_public_key_bytes(self.encode()[:])
  }
}

///|
/// Verify a signature against this public key.
pub fn PublicKey::verify(
  self : PublicKey,
  msg : BytesView,
  sig : BytesView,
) -> Bool {
  match self.kind {
    Ed25519 => {
      let pk = @ed25519.PublicKey::new(self.data[:]) catch { _ => return false }
      pk.verify(msg, sig)
    }
    Secp256k1 => {
      let pk = @ecdsa.PublicKey::new(
        self.data[:],
        curve=@curve.Curve::Secp256k1,
      ) catch {
        _ => return false
      }
      pk.verify(msg, sig)
    }
    EcdsaP256 => {
      let pk = @ecdsa.PublicKey::new(self.data[:], curve=@curve.Curve::P256) catch {
        _ => return false
      }
      pk.verify(msg, sig)
    }
    Rsa => {
      let (n, e) = decode_rsa_pub(self.data[:]) catch { _ => return false }
      let pk = @rsa.PublicKey::new(n[:], e[:], digest=@rsa.Digest::Sha256) catch {
        _ => return false
      }
      pk.verify(msg, sig)
    }
  }
}

///|
fn encode_rsa_pub(n : BytesView, e : BytesView) -> Bytes {
  let w = @wire.Writer::new()
  w.bytes_(1, n.to_owned())
  w.bytes_(2, e.to_owned())
  w.to_bytes()
}

///|
fn decode_rsa_pub(raw : BytesView) -> (Bytes, Bytes) raise IdError {
  let r = @wire.ViewReader::new(raw)
  let mut n : Bytes = b""
  let mut e : Bytes = b""
  while !r.eof() {
    let (field, wt) = r.read_tag() catch {
      _ => raise CryptoFailed("bad rsa pub tag")
    }
    match (field, wt) {
      (1, @wire.WireType::LengthDelimited) =>
        n = r.read_bytes() catch { _ => raise CryptoFailed("bad rsa modulus") }
      (2, @wire.WireType::LengthDelimited) =>
        e = r.read_bytes() catch { _ => raise CryptoFailed("bad rsa exponent") }
      _ => r.skip(wt) catch { _ => raise CryptoFailed("bad rsa field") }
    }
  }
  if n.length() == 0 || e.length() == 0 {
    raise CryptoFailed("incomplete rsa public key")
  }
  (n, e)
}

///|
/// Multi-algorithm keypair used to derive a PeerId and sign messages or envelopes.
pub struct Keypair {
  kind : KeyType
  ed_priv : @ed25519.PrivateKey?
  ec_priv : @ecdsa.PrivateKey?
  rsa_priv : @rsa.PrivateKey?
  pub_key : PublicKey
}

///|
/// Build an Ed25519 keypair from a 32-byte seed.
pub fn Keypair::from_seed(seed32 : BytesView) -> Keypair {
  let priv_key = @ed25519.PrivateKey::of_secret(seed32)
  let pk = priv_key.public()
  let pub_key : PublicKey = { kind: KeyType::Ed25519, data: pk.bytes(), }
  {
    kind: KeyType::Ed25519,
    ed_priv: Some(priv_key),
    ec_priv: None,
    rsa_priv: None,
    pub_key,
  }
}

///|
/// Build a Secp256k1 keypair from a 32-byte private scalar.
pub fn Keypair::from_secp256k1_seed(
  seed32 : BytesView,
) -> Keypair raise IdError {
  let priv_key = @ecdsa.PrivateKey::new(seed32, curve=@curve.Curve::Secp256k1) catch {
    _ => raise CryptoFailed("invalid secp256k1 secret key")
  }
  let pk = priv_key.public()
  let pub_key : PublicKey = { kind: KeyType::Secp256k1, data: pk.bytes(), }
  {
    kind: KeyType::Secp256k1,
    ed_priv: None,
    ec_priv: Some(priv_key),
    rsa_priv: None,
    pub_key,
  }
}

///|
/// Build an ECDSA P-256 keypair from a 32-byte private scalar.
pub fn Keypair::from_ecdsa_seed(seed32 : BytesView) -> Keypair raise IdError {
  let priv_key = @ecdsa.PrivateKey::new(seed32, curve=@curve.Curve::P256) catch {
    _ => raise CryptoFailed("invalid ecdsa p256 secret key")
  }
  let pk = priv_key.public()
  let pub_key : PublicKey = { kind: KeyType::EcdsaP256, data: pk.bytes(), }
  {
    kind: KeyType::EcdsaP256,
    ed_priv: None,
    ec_priv: Some(priv_key),
    rsa_priv: None,
    pub_key,
  }
}

///|
/// Wrap an RSA private key as a libp2p keypair.
pub fn Keypair::from_rsa(priv_key : @rsa.PrivateKey) -> Keypair {
  let pk = priv_key.public()
  let pub_key : PublicKey = {
    kind: KeyType::Rsa,
    data: encode_rsa_pub(pk.modulus()[:], pk.exponent()[:]),
  }
  {
    kind: KeyType::Rsa,
    ed_priv: None,
    ec_priv: None,
    rsa_priv: Some(priv_key),
    pub_key,
  }
}

///|
/// Return the algorithm-tagged public key.
pub fn Keypair::public_key(self : Keypair) -> PublicKey {
  self.pub_key
}

///|
/// Return the key algorithm tag.
pub fn Keypair::key_type(self : Keypair) -> KeyType {
  self.kind
}

///|
/// Derive the PeerId of the public key.
pub fn Keypair::peer_id(self : Keypair, inline~ : Bool = false) -> PeerId {
  self.pub_key.peer_id(inline~)
}

///|
/// Sign a message with the private key.
pub fn Keypair::sign(self : Keypair, msg : BytesView) -> Bytes {
  match self.kind {
    Ed25519 => self.ed_priv.unwrap().sign(msg)
    Secp256k1 | EcdsaP256 => self.ec_priv.unwrap().sign(msg)
    Rsa => self.rsa_priv.unwrap().sign(msg)
  }
}

///|
/// Verify a signature against the public key.
pub fn Keypair::verify(
  self : Keypair,
  msg : BytesView,
  sig : BytesView,
) -> Bool {
  self.pub_key.verify(msg, sig)
}
