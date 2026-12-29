///|
/// One protocol segment of a multiaddr.
#derive(Eq, Debug)
pub(all) enum Protocol {
  Ip4(@moonip.Addr)
  Ip6(@moonip.Addr)
  Tcp(Int32)
  Udp(Int32)
  QuicV1
  WebTransport
  CertHash(Bytes)
  Dns(String)
  Dns4(String)
  Dns6(String)
  Dnsaddr(String)
  Ws
  Wss
  WebRtcDirect
  P2pCircuit
  Memory(UInt64)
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
fn parse_u64(s : String) -> UInt64 raise IdError {
  if s.length() == 0 {
    raise InvalidMultiaddr("empty integer")
  }
  let mut acc = 0UL
  for ch in s {
    let code = ch.to_int()
    if code < 48 || code > 57 {
      raise InvalidMultiaddr("bad integer digit")
    }
    acc = acc * 10UL + (code - 48).to_uint64()
  }
  acc
}

///|
fn need_arg(
  parts : Array[String],
  i : Int32,
  name : String,
) -> String raise IdError {
  if i + 1 >= parts.length() {
    raise InvalidMultiaddr("missing " + name)
  }
  parts[i + 1]
}

///|
/// Parse slash-delimited text such as `/ip4/127.0.0.1/tcp/4001/p2p/<peer>`.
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
        let addr = @moonip.Addr::parse(need_arg(parts, i, "ip4 address")[:]) catch {
          _ => raise InvalidMultiaddr("bad ip4 address")
        }
        if !addr.is_v4() {
          raise InvalidMultiaddr("expected ip4 address")
        }
        protos.push(Protocol::Ip4(addr))
        i = i + 2
      }
      "ip6" => {
        let addr = @moonip.Addr::parse(need_arg(parts, i, "ip6 address")[:]) catch {
          _ => raise InvalidMultiaddr("bad ip6 address")
        }
        if !addr.is_v6() {
          raise InvalidMultiaddr("expected ip6 address")
        }
        protos.push(Protocol::Ip6(addr))
        i = i + 2
      }
      "tcp" => {
        protos.push(Protocol::Tcp(parse_port(need_arg(parts, i, "tcp port"))))
        i = i + 2
      }
      "udp" => {
        protos.push(Protocol::Udp(parse_port(need_arg(parts, i, "udp port"))))
        i = i + 2
      }
      "quic-v1" => {
        protos.push(Protocol::QuicV1)
        i = i + 1
      }
      "webtransport" => {
        protos.push(Protocol::WebTransport)
        i = i + 1
      }
      "certhash" => {
        let raw = @multibase.decode(need_arg(parts, i, "certhash")[:]) catch {
          _ => raise InvalidMultiaddr("invalid certhash multibase")
        }
        protos.push(Protocol::CertHash(raw))
        i = i + 2
      }
      "dns" => {
        protos.push(Protocol::Dns(need_arg(parts, i, "dns host")))
        i = i + 2
      }
      "dns4" => {
        protos.push(Protocol::Dns4(need_arg(parts, i, "dns4 host")))
        i = i + 2
      }
      "dns6" => {
        protos.push(Protocol::Dns6(need_arg(parts, i, "dns6 host")))
        i = i + 2
      }
      "dnsaddr" => {
        protos.push(Protocol::Dnsaddr(need_arg(parts, i, "dnsaddr host")))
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
      "p2p-circuit" => {
        protos.push(Protocol::P2pCircuit)
        i = i + 1
      }
      "memory" => {
        protos.push(
          Protocol::Memory(parse_u64(need_arg(parts, i, "memory id"))),
        )
        i = i + 2
      }
      "p2p" => {
        let pid = PeerId::from_base58(need_arg(parts, i, "peer id")[:])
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
      WebTransport => buf.write_string("/webtransport")
      CertHash(h) =>
        buf.write_string(
          "/certhash/" +
          @multibase.encode(h[:], base=@multibase.Base::Base64Url),
        )
      Dns(h) => buf.write_string("/dns/" + h)
      Dns4(h) => buf.write_string("/dns4/" + h)
      Dns6(h) => buf.write_string("/dns6/" + h)
      Dnsaddr(h) => buf.write_string("/dnsaddr/" + h)
      Ws => buf.write_string("/ws")
      Wss => buf.write_string("/wss")
      WebRtcDirect => buf.write_string("/webrtc-direct")
      P2pCircuit => buf.write_string("/p2p-circuit")
      Memory(id) => buf.write_string("/memory/" + id.to_string())
      P2p(pid) => buf.write_string("/p2p/" + pid.to_base58())
    }
  }
  buf.to_string()
}

///|
/// Iterate over protocol segments in order.
pub fn Multiaddr::iter(self : Multiaddr) -> Iter[Protocol] {
  self.protocols.iter()
}

///|
/// Extract the trailing PeerId if present.
pub fn Multiaddr::peer_id(self : Multiaddr) -> PeerId? {
  let mut out : PeerId? = None
  for p in self.protocols {
    match p {
      P2p(pid) => out = Some(pid)
      _ => ()
    }
  }
  out
}

///|
/// Return true when the address routes through a Circuit Relay v2 (`/p2p-circuit`).
pub fn Multiaddr::is_relayed(self : Multiaddr) -> Bool {
  self.protocols.contains(Protocol::P2pCircuit)
}

///|
pub impl Show for Multiaddr with fn output(self, logger) {
  logger.write_string(self.to_string())
}

///|
pub impl @json.ToJson for Multiaddr with fn to_json(self) {
  @json.Json::string(self.to_string())
}

///|
pub impl @json.FromJson for Multiaddr with fn from_json(json, path) {
  match json {
    String(s) =>
      Multiaddr::parse(s[:]) catch {
        _ => raise @json.JsonDecodeError((path, "invalid Multiaddr"))
      }
    _ => raise @json.JsonDecodeError((path, "expected string for Multiaddr"))
  }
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
