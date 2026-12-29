///|
/// Standard libp2p Rendezvous protocol identifier.
pub let protocol_rendezvous : String = "/rendezvous/1.0.0"

///|
/// Registration entry stored by a Rendezvous server.
#derive(Eq, Debug)
pub(all) struct Registration {
  ns : String
  peer : @id.PeerId
  addrs : Array[@id.Multiaddr]
  ttl_ms : UInt64
  expires_ms : UInt64
}

///|
/// Response returned by a Rendezvous `DISCOVER` query with pagination cookie.
#derive(Eq, Debug)
pub(all) struct DiscoverReply {
  registrations : Array[Registration]
  cookie : Bytes?
}

///|
/// Encode a Rendezvous `REGISTER` request payload.
pub fn encode_register(
  ns : String,
  peer : @id.PeerId,
  addrs : Array[@id.Multiaddr],
  ttl_ms : UInt64,
) -> Bytes {
  let w = @wire.Writer::new()
  w.string_(1, ns)
  w.bytes_(2, peer.bytes())
  for addr in addrs {
    w.bytes_(3, addr.encode())
  }
  w.uint64(4, ttl_ms)
  w.to_bytes()
}

///|
/// Decode a Rendezvous `REGISTER` request payload.
pub fn decode_register(
  raw : BytesView,
  now_ms : UInt64,
) -> Registration raise DiscoverError {
  let r = @wire.ViewReader::new(raw)
  let mut ns = ""
  let mut pid_bytes : Bytes = b""
  let addrs : Array[@id.Multiaddr] = []
  let mut ttl_ms = 0UL
  while !r.eof() {
    let (field, wt) = r.read_tag() catch {
      _ => raise Malformed("bad rendezvous tag")
    }
    match (field, wt) {
      (1, @wire.WireType::LengthDelimited) =>
        ns = r.read_string() catch { _ => raise Malformed("bad namespace") }
      (2, @wire.WireType::LengthDelimited) =>
        pid_bytes = r.read_bytes() catch { _ => raise Malformed("bad peer id") }
      (3, @wire.WireType::LengthDelimited) => {
        let ab = r.read_bytes() catch { _ => raise Malformed("bad addr") }
        let ma = @id.Multiaddr::decode(ab[:]) catch {
          _ => raise Malformed("invalid multiaddr")
        }
        addrs.push(ma)
      }
      (4, @wire.WireType::Varint) =>
        ttl_ms = r.read_uint64() catch { _ => raise Malformed("bad ttl") }
      _ => r.skip(wt) catch { _ => raise Malformed("bad rendezvous field") }
    }
  }
  let peer = @id.PeerId::from_bytes(pid_bytes[:]) catch {
    _ => raise Malformed("invalid peer id bytes")
  }
  { ns, peer, addrs, ttl_ms, expires_ms: now_ms + ttl_ms, }
}

///|
/// Stateful Rendezvous `/rendezvous/1.0.0` server supporting namespace registration,
/// TTL expiration cleanup, and cursor-cookie paginated discovery.
pub struct RendezvousServer {
  namespaces : Map[String, Array[Registration]]
  default_ttl_ms : UInt64
}

///|
/// Create an empty Rendezvous server.
pub fn RendezvousServer::new(
  default_ttl_ms~ : UInt64 = 7200000UL,
) -> RendezvousServer {
  { namespaces: Map([]), default_ttl_ms, }
}

///|
/// Register or refresh `peer` under namespace `ns` with TTL `ttl_ms`.
pub fn RendezvousServer::register(
  self : RendezvousServer,
  ns : String,
  peer : @id.PeerId,
  addrs : Array[@id.Multiaddr],
  now_ms : UInt64,
  ttl_ms? : UInt64,
) -> Registration raise DiscoverError {
  if ns.length() == 0 {
    raise InvalidNamespace("namespace cannot be empty")
  }
  let ttl = ttl_ms.unwrap_or(self.default_ttl_ms)
  let entry : Registration = {
    ns,
    peer,
    addrs,
    ttl_ms: ttl,
    expires_ms: now_ms + ttl,
  }
  let list = self.namespaces
    .get(ns)
    .unwrap_or([])
    .filter(fn(r) { r.peer != peer && r.expires_ms > now_ms })
  list.push(entry)
  self.namespaces[ns] = list
  entry
}

///|
/// Remove `peer` from namespace `ns`.
pub fn RendezvousServer::unregister(
  self : RendezvousServer,
  ns : String,
  peer : @id.PeerId,
) -> Unit {
  match self.namespaces.get(ns) {
    Some(list) => self.namespaces[ns] = list.filter(fn(r) { r.peer != peer })
    None => ()
  }
}

///|
/// Purge expired entries across all namespaces at `now_ms`.
pub fn RendezvousServer::gc(self : RendezvousServer, now_ms : UInt64) -> Unit {
  for ns, list in self.namespaces {
    self.namespaces[ns] = list.filter(fn(r) { r.expires_ms > now_ms })
  }
}

///|
/// Discover active registrations in `ns` up to `limit` items starting at `offset` cookie.
pub fn RendezvousServer::discover(
  self : RendezvousServer,
  ns : String,
  now_ms : UInt64,
  limit~ : Int32 = 16,
  cookie? : BytesView,
) -> DiscoverReply {
  let active = self.namespaces
    .get(ns)
    .unwrap_or([])
    .filter(fn(r) { r.expires_ms > now_ms })
  self.namespaces[ns] = active
  let offset = match cookie {
    Some(c) =>
      if c.length() >= 4 {
        (c[0].to_int() << 24) |
        (c[1].to_int() << 16) |
        (c[2].to_int() << 8) |
        c[3].to_int()
      } else {
        0
      }
    None => 0
  }
  let out : Array[Registration] = []
  let mut i = offset
  while i < active.length() && out.length() < limit {
    out.push(active[i])
    i = i + 1
  }
  let next_cookie = if i < active.length() {
    let buf = Buffer()
    buf.write_byte(((i >> 24) & 0xff).to_byte())
    buf.write_byte(((i >> 16) & 0xff).to_byte())
    buf.write_byte(((i >> 8) & 0xff).to_byte())
    buf.write_byte((i & 0xff).to_byte())
    Some(buf.to_bytes())
  } else {
    None
  }
  { registrations: out, cookie: next_cookie, }
}
