///|
/// Domain prefix signed by libp2p identity keys during Noise XX handshakes.
pub let noise_sig_prefix : String = "noise-libp2p-static-key:"

///|
/// Protocol name hashed as initial Noise XX chaining key.
pub let noise_protocol_name : String = "Noise_XX_25519_ChaChaPoly_SHA256"

///|
/// Handshake payload exchanged in Noise XX messages 2 and 3.
#derive(Eq, Debug)
pub(all) struct NoisePayload {
  identity_key : @id.PublicKey
  identity_sig : Bytes
  certhashes : Array[Bytes]
}

///|
/// Create a signed `NoisePayload` binding `static_pub` to `identity`.
pub fn NoisePayload::sign(
  identity : @id.Keypair,
  static_pub : BytesView,
  certhashes~ : Array[Bytes] = [],
) -> NoisePayload {
  let buf = Buffer()
  buf.write_bytesview(@utf8.encode(noise_sig_prefix)[:])
  buf.write_bytesview(static_pub)
  let identity_sig = identity.sign(buf.to_bytes()[:])
  { identity_key: identity.public_key(), identity_sig, certhashes, }
}

///|
/// Verify the identity signature binds `remote_static_pub` to `identity_key`.
pub fn NoisePayload::verify(
  self : NoisePayload,
  remote_static_pub : BytesView,
) -> Bool {
  let buf = Buffer()
  buf.write_bytesview(@utf8.encode(noise_sig_prefix)[:])
  buf.write_bytesview(remote_static_pub)
  self.identity_key.verify(buf.to_bytes()[:], self.identity_sig[:])
}

///|
/// Encode a `NoisePayload` using libp2p-noise protobuf tags (1=identity_key, 2=identity_sig, 4=extensions).
pub fn NoisePayload::encode(self : NoisePayload) -> Bytes {
  let w = @wire.Writer::new()
  w.bytes_(1, self.identity_key.encode())
  w.bytes_(2, self.identity_sig)
  if self.certhashes.length() > 0 {
    let ext = @wire.Writer::new()
    for ch in self.certhashes {
      ext.bytes_(1, ch)
    }
    w.bytes_(4, ext.to_bytes())
  }
  w.to_bytes()
}

///|
/// Decode a `NoisePayload` from protobuf wire bytes.
pub fn NoisePayload::decode(raw : BytesView) -> NoisePayload raise MuxError {
  let r = @wire.ViewReader::new(raw)
  let mut id_key_bytes : Bytes = b""
  let mut identity_sig : Bytes = b""
  let certhashes : Array[Bytes] = []
  while !r.eof() {
    let (field, wt) = r.read_tag() catch {
      _ => raise NoiseError("bad noise payload tag")
    }
    match (field, wt) {
      (1, @wire.WireType::LengthDelimited) =>
        id_key_bytes = r.read_bytes() catch {
          _ => raise NoiseError("bad identity_key")
        }
      (2, @wire.WireType::LengthDelimited) =>
        identity_sig = r.read_bytes() catch {
          _ => raise NoiseError("bad identity_sig")
        }
      (4, @wire.WireType::LengthDelimited) => {
        let ext_bytes = r.read_bytes() catch {
          _ => raise NoiseError("bad noise extensions")
        }
        let er = @wire.ViewReader::new(ext_bytes[:])
        while !er.eof() {
          let (ef, ewt) = er.read_tag() catch {
            _ => raise NoiseError("bad noise ext tag")
          }
          match (ef, ewt) {
            (1, @wire.WireType::LengthDelimited) => {
              let ch = er.read_bytes() catch {
                _ => raise NoiseError("bad certhash")
              }
              certhashes.push(ch)
            }
            _ =>
              er.skip(ewt) catch {
                _ => raise NoiseError("bad noise ext field")
              }
          }
        }
      }
      _ => r.skip(wt) catch { _ => raise NoiseError("bad noise payload field") }
    }
  }
  let identity_key = @id.PublicKey::decode(id_key_bytes[:]) catch {
    _ => raise NoiseError("invalid identity public key in noise payload")
  }
  { identity_key, identity_sig, certhashes, }
}
