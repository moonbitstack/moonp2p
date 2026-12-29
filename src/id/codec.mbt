///|
fn write_str_proto(buf : Buffer, code : UInt64, s : String) -> Unit {
  @leb128.write(buf, code)
  let hb = @utf8.encode(s)
  @leb128.write(buf, hb.length().to_uint64())
  buf.write_bytesview(hb[:])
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
      WebTransport => @leb128.write(buf, 465UL)
      CertHash(h) => {
        @leb128.write(buf, 466UL)
        @leb128.write(buf, h.length().to_uint64())
        buf.write_bytesview(h[:])
      }
      Dns(h) => write_str_proto(buf, 53UL, h)
      Dns4(h) => write_str_proto(buf, 54UL, h)
      Dns6(h) => write_str_proto(buf, 55UL, h)
      Dnsaddr(h) => write_str_proto(buf, 56UL, h)
      Ws => @leb128.write(buf, 477UL)
      Wss => @leb128.write(buf, 478UL)
      WebRtcDirect => @leb128.write(buf, 280UL)
      P2pCircuit => @leb128.write(buf, 290UL)
      Memory(id) => {
        @leb128.write(buf, 777UL)
        @fixed.write_u64(buf, id, order=@fixed.Order::Big)
      }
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
fn read_len_bytes(
  bs : BytesView,
  pos : Int32,
  label : String,
) -> (BytesView, Int32) raise IdError {
  let (slen, su) = @leb128.decode(bs, at=pos) catch {
    _ => raise InvalidMultiaddr("bad " + label + " length")
  }
  let start = pos + su
  let l = slen.to_int()
  if l < 0 || start + l > bs.length() {
    raise InvalidMultiaddr("truncated " + label)
  }
  (bs[start:start + l], start + l)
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
      6UL | 273UL => {
        let port = @fixed.read_u16(bs, at=pos, order=@fixed.Order::Big).unwrap_or(
          -1,
        )
        if port < 0 {
          raise InvalidMultiaddr("truncated port")
        }
        protos.push(
          if code == 6UL {
            Protocol::Tcp(port)
          } else {
            Protocol::Udp(port)
          },
        )
        pos = pos + 2
      }
      461UL => protos.push(Protocol::QuicV1)
      465UL => protos.push(Protocol::WebTransport)
      466UL => {
        let (slice, next) = read_len_bytes(bs, pos, "certhash")
        protos.push(Protocol::CertHash(slice.to_owned()))
        pos = next
      }
      53UL | 54UL | 55UL | 56UL => {
        let (slice, next) = read_len_bytes(bs, pos, "dns host")
        let host = @utf8.decode(slice) catch {
          _ => raise InvalidMultiaddr("bad dns utf8")
        }
        let seg = match code {
          53UL => Protocol::Dns(host)
          54UL => Protocol::Dns4(host)
          55UL => Protocol::Dns6(host)
          _ => Protocol::Dnsaddr(host)
        }
        protos.push(seg)
        pos = next
      }
      280UL => protos.push(Protocol::WebRtcDirect)
      290UL => protos.push(Protocol::P2pCircuit)
      777UL => {
        let id = @fixed.read_u64(bs, at=pos, order=@fixed.Order::Big).unwrap_or(
          0UL,
        )
        if pos + 8 > bs.length() {
          raise InvalidMultiaddr("truncated memory id")
        }
        protos.push(Protocol::Memory(id))
        pos = pos + 8
      }
      477UL => protos.push(Protocol::Ws)
      478UL => protos.push(Protocol::Wss)
      421UL => {
        let (slice, next) = read_len_bytes(bs, pos, "p2p multihash")
        protos.push(Protocol::P2p({ multihash: slice.to_owned(), }))
        pos = next
      }
      _ => raise InvalidMultiaddr("unknown multiaddr code")
    }
  }
  { protocols: protos, }
}
