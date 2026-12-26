///|
/// Errors raised while decoding peer ids, multiaddrs, or identities.
#derive(Eq, Debug)
pub(all) suberror IdError {
  InvalidPeerId(String)
  InvalidMultiaddr(String)
  CryptoFailed(String)
}

///|
/// SHA-256 multihash peer identity: 34 bytes, rendered as base58btc.
#derive(Eq, Compare, Hash, Debug)
pub struct PeerId {
  multihash : Bytes
}

///|
/// Ed25519 keypair used to derive a PeerId and sign messages.
pub struct Keypair {
  priv_key : @ed25519.PrivateKey
  pub_key : @ed25519.PublicKey
}

///|
/// Build a keypair from a 32-byte seed.
pub fn Keypair::from_seed(seed32 : BytesView) -> Keypair {
  let priv_key = @ed25519.PrivateKey::of_secret(seed32)
  let pub_key = priv_key.public()
  { priv_key, pub_key, }
}

///|
/// Derive the SHA-256 multihash PeerId of the public key.
pub fn Keypair::peer_id(self : Keypair) -> PeerId {
  let digest = @sha2.hash(self.pub_key.bytes()[:], kind=@sha2.Kind::Sha256)
  let buf = Buffer()
  buf.write_byte(b'\x12')
  buf.write_byte(b'\x20')
  buf.write_bytesview(digest[:])
  { multihash: buf.to_bytes(), }
}

///|
/// Sign a message with the private key.
pub fn Keypair::sign(self : Keypair, msg : BytesView) -> Bytes {
  self.priv_key.sign(msg)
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

///|
/// Encode the multihash as a base58btc string.
pub fn PeerId::to_base58(self : PeerId) -> String {
  @base58.encode(self.multihash[:])
}

///|
/// Decode a 34-byte SHA-256 multihash from base58btc, raising IdError otherwise.
pub fn PeerId::from_base58(s : StringView) -> PeerId raise IdError {
  let raw = @base58.decode(s) catch {
    _ => raise InvalidPeerId("invalid base58 peer id")
  }
  if raw.length() != 34 || raw[0] != b'\x12' || raw[1] != b'\x20' {
    raise InvalidPeerId("expected 34-byte sha256 multihash")
  }
  { multihash: raw, }
}

///|
/// Return the raw multihash bytes: 0x12 0x20 followed by the 32-byte digest.
pub fn PeerId::bytes(self : PeerId) -> Bytes {
  self.multihash
}

///|
/// One protocol segment of a multiaddr.
#derive(Eq, Debug)
pub(all) enum Protocol {
  Ip4(@moonip.Addr)
  Ip6(@moonip.Addr)
  Tcp(Int32)
  Udp(Int32)
  QuicV1
  Dns(String)
  Dns4(String)
  Dns6(String)
  Dnsaddr(String)
  Ws
  Wss
  WebRtcDirect
  P2p(PeerId)
}

///|
/// Ordered list of multiaddr protocol segments.
#derive(Eq, Debug)
pub struct Multiaddr {
  protocols : Array[Protocol]
}

///|
fn parse_port(s : String) -> Int32 raise IdError {
  if s.length() == 0 {
    raise InvalidMultiaddr("empty port")
  }
  let mut acc = 0
  for ch in s {
    let code = ch.to_int()
    if code < 48 || code > 57 {
      raise InvalidMultiaddr("bad port digit")
    }
    acc = acc * 10 + (code - 48)
    if acc > 65535 {
      raise InvalidMultiaddr("port out of range")
    }
  }
  acc
}

///|
/// Parse slash-delimited text such as /ip4/127.0.0.1/tcp/4001/p2p/<peer>.
pub fn Multiaddr::parse(s : StringView) -> Multiaddr raise IdError {
  let text = s.to_owned()
  if !text.has_prefix("/") {
    raise InvalidMultiaddr("multiaddr must start with /")
  }
  let parts : Array[String] = []
  for seg in text[1:].split("/") {
    parts.push(seg.to_owned())
  }
  let protos : Array[Protocol] = []
  let mut i = 0
  while i < parts.length() {
    let tag = parts[i]
    match tag {
      "ip4" => {
        if i + 1 >= parts.length() {
          raise InvalidMultiaddr("missing ip4 address")
        }
        let addr = @moonip.Addr::parse(parts[i + 1][:]) catch {
          _ => raise InvalidMultiaddr("bad ip4 address")
        }
        if !addr.is_v4() {
          raise InvalidMultiaddr("expected ip4 address")
        }
        protos.push(Protocol::Ip4(addr))
        i = i + 2
      }
      "ip6" => {
        if i + 1 >= parts.length() {
          raise InvalidMultiaddr("missing ip6 address")
        }
        let addr = @moonip.Addr::parse(parts[i + 1][:]) catch {
          _ => raise InvalidMultiaddr("bad ip6 address")
        }
        if !addr.is_v6() {
          raise InvalidMultiaddr("expected ip6 address")
        }
        protos.push(Protocol::Ip6(addr))
        i = i + 2
      }
      "tcp" => {
        if i + 1 >= parts.length() {
          raise InvalidMultiaddr("missing tcp port")
        }
        let port = parse_port(parts[i + 1])
        protos.push(Protocol::Tcp(port))
        i = i + 2
      }
      "udp" => {
        if i + 1 >= parts.length() {
          raise InvalidMultiaddr("missing udp port")
        }
        let port = parse_port(parts[i + 1])
        protos.push(Protocol::Udp(port))
        i = i + 2
      }
      "quic-v1" => {
        protos.push(Protocol::QuicV1)
        i = i + 1
      }
      "dns" => {
        if i + 1 >= parts.length() {
          raise InvalidMultiaddr("missing dns host")
        }
        protos.push(Protocol::Dns(parts[i + 1]))
        i = i + 2
      }
      "dns4" => {
        if i + 1 >= parts.length() {
          raise InvalidMultiaddr("missing dns4 host")
        }
        protos.push(Protocol::Dns4(parts[i + 1]))
        i = i + 2
      }
      "dns6" => {
        if i + 1 >= parts.length() {
          raise InvalidMultiaddr("missing dns6 host")
        }
        protos.push(Protocol::Dns6(parts[i + 1]))
        i = i + 2
      }
      "dnsaddr" => {
        if i + 1 >= parts.length() {
          raise InvalidMultiaddr("missing dnsaddr host")
        }
        protos.push(Protocol::Dnsaddr(parts[i + 1]))
        i = i + 2
      }
      "ws" => {
        protos.push(Protocol::Ws)
        i = i + 1
      }
      "wss" => {
        protos.push(Protocol::Wss)
        i = i + 1
      }
      "webrtc-direct" => {
        protos.push(Protocol::WebRtcDirect)
        i = i + 1
      }
      "p2p" => {
        if i + 1 >= parts.length() {
          raise InvalidMultiaddr("missing peer id")
        }
        let pid = PeerId::from_base58(parts[i + 1][:])
        protos.push(Protocol::P2p(pid))
        i = i + 2
      }
      _ => raise InvalidMultiaddr("unsupported protocol: " + tag)
    }
  }
  { protocols: protos, }
}

///|
/// Format the multiaddr as canonical slash-delimited text.
pub fn Multiaddr::to_string(self : Multiaddr) -> String {
  let buf = StringBuilder()
  for p in self.protocols {
    match p {
      Ip4(a) => buf.write_string("/ip4/" + a.to_string())
      Ip6(a) => buf.write_string("/ip6/" + a.to_string())
      Tcp(port) => buf.write_string("/tcp/" + port.to_string())
      Udp(port) => buf.write_string("/udp/" + port.to_string())
      QuicV1 => buf.write_string("/quic-v1")
      Dns(h) => buf.write_string("/dns/" + h)
      Dns4(h) => buf.write_string("/dns4/" + h)
      Dns6(h) => buf.write_string("/dns6/" + h)
      Dnsaddr(h) => buf.write_string("/dnsaddr/" + h)
      Ws => buf.write_string("/ws")
      Wss => buf.write_string("/wss")
      WebRtcDirect => buf.write_string("/webrtc-direct")
      P2p(pid) => buf.write_string("/p2p/" + pid.to_base58())
    }
  }
  buf.to_string()
}

///|
/// Encode the protocols into compact binary multiaddr wire bytes.
pub fn Multiaddr::encode(self : Multiaddr) -> Bytes {
  let buf = Buffer()
  for p in self.protocols {
    match p {
      Ip4(a) => {
        @leb128.write(buf, 4UL)
        buf.write_bytesview(a.encode()[:])
      }
      Ip6(a) => {
        @leb128.write(buf, 41UL)
        buf.write_bytesview(a.encode()[:])
      }
      Tcp(port) => {
        @leb128.write(buf, 6UL)
        @fixed.write_u16(buf, port, order=@fixed.Order::Big)
      }
      Udp(port) => {
        @leb128.write(buf, 273UL)
        @fixed.write_u16(buf, port, order=@fixed.Order::Big)
      }
      QuicV1 => @leb128.write(buf, 461UL)
      Dns(h) => {
        @leb128.write(buf, 53UL)
        let hb = @utf8.encode(h)
        @leb128.write(buf, hb.length().to_uint64())
        buf.write_bytesview(hb[:])
      }
      Dns4(h) => {
        @leb128.write(buf, 54UL)
        let hb = @utf8.encode(h)
        @leb128.write(buf, hb.length().to_uint64())
        buf.write_bytesview(hb[:])
      }
      Dns6(h) => {
        @leb128.write(buf, 55UL)
        let hb = @utf8.encode(h)
        @leb128.write(buf, hb.length().to_uint64())
        buf.write_bytesview(hb[:])
      }
      Dnsaddr(h) => {
        @leb128.write(buf, 56UL)
        let hb = @utf8.encode(h)
        @leb128.write(buf, hb.length().to_uint64())
        buf.write_bytesview(hb[:])
      }
      Ws => @leb128.write(buf, 477UL)
      Wss => @leb128.write(buf, 478UL)
      WebRtcDirect => @leb128.write(buf, 280UL)
      P2p(pid) => {
        @leb128.write(buf, 421UL)
        @leb128.write(buf, pid.multihash.length().to_uint64())
        buf.write_bytesview(pid.multihash[:])
      }
    }
  }
  buf.to_bytes()
}

///|
/// Decode binary multiaddr wire bytes back into a Multiaddr.
pub fn Multiaddr::decode(bs : BytesView) -> Multiaddr raise IdError {
  let protos : Array[Protocol] = []
  let mut pos = 0
  while pos < bs.length() {
    let (code, used) = @leb128.decode(bs, at=pos) catch {
      _ => raise InvalidMultiaddr("bad protocol code")
    }
    pos = pos + used
    match code {
      4UL => {
        if pos + 4 > bs.length() {
          raise InvalidMultiaddr("truncated ip4")
        }
        let addr = @moonip.Addr::decode(bs[pos:pos + 4]) catch {
          _ => raise InvalidMultiaddr("bad ip4 bytes")
        }
        protos.push(Protocol::Ip4(addr))
        pos = pos + 4
      }
      41UL => {
        if pos + 16 > bs.length() {
          raise InvalidMultiaddr("truncated ip6")
        }
        let addr = @moonip.Addr::decode(bs[pos:pos + 16]) catch {
          _ => raise InvalidMultiaddr("bad ip6 bytes")
        }
        protos.push(Protocol::Ip6(addr))
        pos = pos + 16
      }
      6UL => {
        let port = @fixed.read_u16(bs, at=pos, order=@fixed.Order::Big).unwrap_or(
          -1,
        )
        if port < 0 {
          raise InvalidMultiaddr("truncated tcp port")
        }
        protos.push(Protocol::Tcp(port))
        pos = pos + 2
      }
      273UL => {
        let port = @fixed.read_u16(bs, at=pos, order=@fixed.Order::Big).unwrap_or(
          -1,
        )
        if port < 0 {
          raise InvalidMultiaddr("truncated udp port")
        }
        protos.push(Protocol::Udp(port))
        pos = pos + 2
      }
      461UL => protos.push(Protocol::QuicV1)
      53UL | 54UL | 55UL | 56UL => {
        let (slen, su) = @leb128.decode(bs, at=pos) catch {
          _ => raise InvalidMultiaddr("bad dns length")
        }
        pos = pos + su
        let l = slen.to_int()
        if pos + l > bs.length() {
          raise InvalidMultiaddr("truncated dns host")
        }
        let host = @utf8.decode(bs[pos:pos + l]) catch {
          _ => raise InvalidMultiaddr("bad dns utf8")
        }
        let seg = match code {
          53UL => Protocol::Dns(host)
          54UL => Protocol::Dns4(host)
          55UL => Protocol::Dns6(host)
          _ => Protocol::Dnsaddr(host)
        }
        protos.push(seg)
        pos = pos + l
      }
      280UL => protos.push(Protocol::WebRtcDirect)
      477UL => protos.push(Protocol::Ws)
      478UL => protos.push(Protocol::Wss)
      421UL => {
        let (plen, pu) = @leb128.decode(bs, at=pos) catch {
          _ => raise InvalidMultiaddr("bad p2p length")
        }
        pos = pos + pu
        let l = plen.to_int()
        if pos + l > bs.length() {
          raise InvalidMultiaddr("truncated p2p multihash")
        }
        protos.push(Protocol::P2p({ multihash: bs[pos:pos + l].to_owned(), }))
        pos = pos + l
      }
      _ => raise InvalidMultiaddr("unknown multiaddr code")
    }
  }
  { protocols: protos, }
}

///|
/// Parse a libp2p DNSADDR TXT record payload (`dnsaddr=/ip4/...`).
pub fn parse_dnsaddr_txt(txt : BytesView) -> Multiaddr raise IdError {
  let raw = @utf8.decode(txt) catch {
    _ => raise InvalidMultiaddr("non-utf8 dnsaddr txt")
  }
  let trimmed = raw.trim(chars=" \t\r\n").to_owned()
  if !trimmed.has_prefix("dnsaddr=") {
    raise InvalidMultiaddr("missing dnsaddr= prefix")
  }
  Multiaddr::parse(trimmed[8:])
}
