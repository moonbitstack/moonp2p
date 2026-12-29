///|
/// Standard Kademlia DHT protocol identifier (`/ipfs/kad/1.0.0`).
pub let protocol_kad : String = "/ipfs/kad/1.0.0"

///|
/// Kademlia RPC message types per `/ipfs/kad/1.0.0`.
#derive(Eq, Debug)
pub(all) enum KadMsgType {
  PutValue
  GetValue
  AddProvider
  GetProviders
  FindNode
  Ping
}

///|
fn KadMsgType::code(self : KadMsgType) -> Int32 {
  match self {
    PutValue => 0
    GetValue => 1
    AddProvider => 2
    GetProviders => 3
    FindNode => 4
    Ping => 5
  }
}

///|
fn KadMsgType::from_code(c : Int32) -> KadMsgType raise KadError {
  match c {
    0 => KadMsgType::PutValue
    1 => KadMsgType::GetValue
    2 => KadMsgType::AddProvider
    3 => KadMsgType::GetProviders
    4 => KadMsgType::FindNode
    5 => KadMsgType::Ping
    _ => raise Malformed("unknown kad message type")
  }
}

///|
/// Peer entry embedded inside Kademlia RPC messages.
#derive(Eq, Debug)
pub(all) struct KadPeer {
  id : @id.PeerId
  addrs : Array[@id.Multiaddr]
}

///|
/// Encode a `KadPeer` entry.
pub fn KadPeer::encode(self : KadPeer) -> Bytes {
  let w = @wire.Writer::new()
  w.bytes_(1, self.id.bytes())
  for addr in self.addrs {
    w.bytes_(2, addr.encode())
  }
  w.to_bytes()
}

///|
/// Decode a `KadPeer` entry.
pub fn KadPeer::decode(raw : BytesView) -> KadPeer raise KadError {
  let r = @wire.ViewReader::new(raw)
  let mut id_bytes : Bytes = b""
  let addrs : Array[@id.Multiaddr] = []
  while !r.eof() {
    let (field, wt) = r.read_tag() catch {
      _ => raise Malformed("bad kad peer tag")
    }
    match (field, wt) {
      (1, @wire.WireType::LengthDelimited) =>
        id_bytes = r.read_bytes() catch {
          _ => raise Malformed("bad kad peer id")
        }
      (2, @wire.WireType::LengthDelimited) => {
        let ab = r.read_bytes() catch {
          _ => raise Malformed("bad kad peer addr")
        }
        let ma = @id.Multiaddr::decode(ab[:]) catch {
          _ => raise Malformed("invalid kad multiaddr")
        }
        addrs.push(ma)
      }
      _ => r.skip(wt) catch { _ => raise Malformed("bad kad peer field") }
    }
  }
  let id = @id.PeerId::from_bytes(id_bytes[:]) catch {
    _ => raise Malformed("invalid kad peer id bytes")
  }
  { id, addrs, }
}

///|
/// DHT record carried in `PUT_VALUE` and `GET_VALUE` RPCs.
#derive(Eq, Debug)
pub(all) struct KadRecord {
  key : Bytes
  value : Bytes
  time_received : String
}

///|
/// Encode a `KadRecord`.
pub fn KadRecord::encode(self : KadRecord) -> Bytes {
  let w = @wire.Writer::new()
  w.bytes_(1, self.key)
  w.bytes_(2, self.value)
  if self.time_received.length() > 0 {
    w.string_(5, self.time_received)
  }
  w.to_bytes()
}

///|
/// Decode a `KadRecord`.
pub fn KadRecord::decode(raw : BytesView) -> KadRecord raise KadError {
  let r = @wire.ViewReader::new(raw)
  let mut key : Bytes = b""
  let mut value : Bytes = b""
  let mut time_received = ""
  while !r.eof() {
    let (field, wt) = r.read_tag() catch {
      _ => raise Malformed("bad kad record tag")
    }
    match (field, wt) {
      (1, @wire.WireType::LengthDelimited) =>
        key = r.read_bytes() catch { _ => raise Malformed("bad record key") }
      (2, @wire.WireType::LengthDelimited) =>
        value = r.read_bytes() catch {
          _ => raise Malformed("bad record value")
        }
      (5, @wire.WireType::LengthDelimited) =>
        time_received = r.read_string() catch {
          _ => raise Malformed("bad time_received")
        }
      _ => r.skip(wt) catch { _ => raise Malformed("bad record field") }
    }
  }
  { key, value, time_received, }
}

///|
/// `/ipfs/kad/1.0.0` RPC wire message.
#derive(Eq, Debug)
pub(all) struct KadMessage {
  msg_type : KadMsgType
  key : Bytes
  record : KadRecord?
  closer_peers : Array[KadPeer]
  provider_peers : Array[KadPeer]
}

///|
/// Encode a `KadMessage` to protobuf wire bytes.
pub fn KadMessage::encode(self : KadMessage) -> Bytes {
  let w = @wire.Writer::new()
  w.enum_(1, self.msg_type.code())
  if self.key.length() > 0 {
    w.bytes_(2, self.key)
  }
  match self.record {
    Some(rec) => w.bytes_(3, rec.encode())
    None => ()
  }
  for p in self.closer_peers {
    w.bytes_(8, p.encode())
  }
  for p in self.provider_peers {
    w.bytes_(9, p.encode())
  }
  w.to_bytes()
}

///|
/// Decode a `KadMessage` from protobuf wire bytes.
pub fn KadMessage::decode(raw : BytesView) -> KadMessage raise KadError {
  let r = @wire.ViewReader::new(raw)
  let mut msg_type = KadMsgType::FindNode
  let mut key : Bytes = b""
  let mut record : KadRecord? = None
  let closer_peers : Array[KadPeer] = []
  let provider_peers : Array[KadPeer] = []
  while !r.eof() {
    let (field, wt) = r.read_tag() catch {
      _ => raise Malformed("bad kad msg tag")
    }
    match (field, wt) {
      (1, @wire.WireType::Varint) => {
        let code = r.read_int32() catch {
          _ => raise Malformed("bad kad msg type")
        }
        msg_type = KadMsgType::from_code(code)
      }
      (2, @wire.WireType::LengthDelimited) =>
        key = r.read_bytes() catch { _ => raise Malformed("bad kad key") }
      (3, @wire.WireType::LengthDelimited) => {
        let rb = r.read_bytes() catch { _ => raise Malformed("bad kad record") }
        record = Some(KadRecord::decode(rb[:]))
      }
      (8, @wire.WireType::LengthDelimited) => {
        let pb = r.read_bytes() catch {
          _ => raise Malformed("bad closer peer")
        }
        closer_peers.push(KadPeer::decode(pb[:]))
      }
      (9, @wire.WireType::LengthDelimited) => {
        let pb = r.read_bytes() catch {
          _ => raise Malformed("bad provider peer")
        }
        provider_peers.push(KadPeer::decode(pb[:]))
      }
      _ => r.skip(wt) catch { _ => raise Malformed("bad kad msg field") }
    }
  }
  { msg_type, key, record, closer_peers, provider_peers, }
}
