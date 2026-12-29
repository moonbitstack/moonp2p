///|
/// Libp2p TLS 1.3 X.509 extension OID (`1.3.6.1.4.1.53594.1.1`).
pub let oid_libp2p_tls : String = "1.3.6.1.4.1.53594.1.1"

///|
/// Domain prefix signed inside the libp2p-tls X.509 extension.
pub let tls_key_prefix : String = "libp2p-tls-handshake:"

///|
/// ALPN protocol name negotiated for libp2p over TLS 1.3.
pub let alpn_libp2p : String = "libp2p"

///|
/// Libp2p TLS 1.3 SignedKey extension payload binding a libp2p PeerId to a certificate SPKI.
#derive(Eq, Debug)
pub struct TlsSignedKey {
  public_key : @id.PublicKey
  signature : Bytes
}

///|
/// Sign the certificate's public key bytes with the node's libp2p identity keypair.
pub fn TlsSignedKey::sign(
  identity : @id.Keypair,
  cert_spki : BytesView,
) -> TlsSignedKey {
  let buf = Buffer()
  buf.write_bytesview(@utf8.encode(tls_key_prefix)[:])
  buf.write_bytesview(cert_spki)
  let signature = identity.sign(buf.to_bytes()[:])
  { public_key: identity.public_key(), signature, }
}

///|
/// Verify that the SignedKey extension matches `cert_spki` and, if given, `expected_peer`.
pub fn TlsSignedKey::verify(
  self : TlsSignedKey,
  cert_spki : BytesView,
  expected_peer? : @id.PeerId,
) -> Bool {
  match expected_peer {
    Some(pid) => {
      let p1 = self.public_key.peer_id(inline=false)
      let p2 = self.public_key.peer_id(inline=true)
      if p1 != pid && p2 != pid {
        return false
      }
    }
    None => ()
  }
  let buf = Buffer()
  buf.write_bytesview(@utf8.encode(tls_key_prefix)[:])
  buf.write_bytesview(cert_spki)
  self.public_key.verify(buf.to_bytes()[:], self.signature[:])
}

///|
/// Encode the SignedKey extension using protobuf wire bytes.
pub fn TlsSignedKey::encode(self : TlsSignedKey) -> Bytes {
  let w = @wire.Writer::new()
  w.bytes_(1, self.public_key.encode())
  w.bytes_(2, self.signature)
  w.to_bytes()
}

///|
/// Decode a SignedKey extension from protobuf wire bytes.
pub fn TlsSignedKey::decode(raw : BytesView) -> TlsSignedKey raise MuxError {
  let r = @wire.ViewReader::new(raw)
  let mut pk_bytes : Bytes = b""
  let mut signature : Bytes = b""
  while !r.eof() {
    let (field, wt) = r.read_tag() catch {
      _ => raise NoiseError("bad tls signed key tag")
    }
    match (field, wt) {
      (1, @wire.WireType::LengthDelimited) =>
        pk_bytes = r.read_bytes() catch {
          _ => raise NoiseError("bad tls public key")
        }
      (2, @wire.WireType::LengthDelimited) =>
        signature = r.read_bytes() catch {
          _ => raise NoiseError("bad tls signature")
        }
      _ => r.skip(wt) catch { _ => raise NoiseError("bad tls ext field") }
    }
  }
  let public_key = @id.PublicKey::decode(pk_bytes[:]) catch {
    _ => raise NoiseError("invalid tls public key")
  }
  { public_key, signature, }
}
