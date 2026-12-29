///|
/// Direct Connection Upgrade through Relay (DCUtR) protocol identifier.
pub let protocol_dcutr : String = "/libp2p/dcutr"

///|
/// DCUtR message kind (`CONNECT` = 100, `SYNC` = 300).
#derive(Eq, Debug)
pub(all) enum HolePunchKind {
  Connect
  Sync
}

///|
/// DCUtR hole-punch coordination message exchanged over a relayed stream.
#derive(Eq, Debug)
pub(all) struct HolePunchMsg {
  kind : HolePunchKind
  obs_addrs : Array[@id.Multiaddr]
}

///|
/// Encode a `HolePunchMsg` using protobuf wire bytes.
pub fn HolePunchMsg::encode(self : HolePunchMsg) -> Bytes {
  let w = @wire.Writer::new()
  let code = match self.kind {
    Connect => 100
    Sync => 300
  }
  w.enum_(1, code)
  for addr in self.obs_addrs {
    w.bytes_(2, addr.encode())
  }
  w.to_bytes()
}

///|
/// Decode a `HolePunchMsg` from protobuf wire bytes.
pub fn HolePunchMsg::decode(raw : BytesView) -> HolePunchMsg raise RelayError {
  let r = @wire.ViewReader::new(raw)
  let mut kind = HolePunchKind::Connect
  let obs_addrs : Array[@id.Multiaddr] = []
  while !r.eof() {
    let (field, wt) = r.read_tag() catch {
      _ => raise Malformed("bad dcutr tag")
    }
    match (field, wt) {
      (1, @wire.WireType::Varint) => {
        let code = r.read_int32() catch {
          _ => raise Malformed("bad dcutr kind")
        }
        kind = match code {
          100 => HolePunchKind::Connect
          300 => HolePunchKind::Sync
          _ => raise Malformed("unknown dcutr kind")
        }
      }
      (2, @wire.WireType::LengthDelimited) => {
        let ab = r.read_bytes() catch { _ => raise Malformed("bad dcutr addr") }
        let ma = @id.Multiaddr::decode(ab[:]) catch {
          _ => raise Malformed("invalid dcutr multiaddr")
        }
        obs_addrs.push(ma)
      }
      _ => r.skip(wt) catch { _ => raise Malformed("bad dcutr field") }
    }
  }
  { kind, obs_addrs, }
}

///|
/// Outcome of a DCUtR hole-punch synchronization step with explicit monotonic timestamps.
#derive(Eq, Debug)
pub(all) struct SyncSchedule {
  rtt_ns : Int64
  dial_at_ns : Int64
  targets : Array[@id.Multiaddr]
}

///|
/// Deterministic DCUtR state machine with explicit `now_ns` clock injection.
pub struct HolePuncher {
  local_addrs : Array[@id.Multiaddr]
  mut connect_sent_ns : Int64?
  mut remote_addrs : Array[@id.Multiaddr]
  mut upgraded : Bool
}

///|
/// Create a new DCUtR hole-puncher holding the node's observed external addresses.
pub fn HolePuncher::new(local_addrs : Array[@id.Multiaddr]) -> HolePuncher {
  { local_addrs, connect_sent_ns: None, remote_addrs: [], upgraded: false, }
}

///|
/// Step 1 (initiator): emit `CONNECT` and record the explicit send timestamp `now_ns`.
pub fn HolePuncher::start(self : HolePuncher, now_ns : Int64) -> HolePunchMsg {
  self.connect_sent_ns = Some(now_ns)
  { kind: HolePunchKind::Connect, obs_addrs: self.local_addrs, }
}

///|
/// Step 2 (responder): receive `CONNECT` and echo our own `CONNECT` reply.
pub fn HolePuncher::handle_connect(
  self : HolePuncher,
  msg : HolePunchMsg,
) -> HolePunchMsg {
  self.remote_addrs = msg.obs_addrs
  { kind: HolePunchKind::Connect, obs_addrs: self.local_addrs, }
}

///|
/// Step 3 (initiator): receive responder's `CONNECT`, compute RTT and synchronized
/// simultaneous-open timestamp (`now_ns + rtt_ns / 2`), and return `(SYNC, schedule)`.
pub fn HolePuncher::finish_connect(
  self : HolePuncher,
  reply : HolePunchMsg,
  now_ns : Int64,
) -> (HolePunchMsg, SyncSchedule) raise RelayError {
  let sent = match self.connect_sent_ns {
    Some(t) => t
    None => raise Malformed("connect was not initiated")
  }
  self.remote_addrs = reply.obs_addrs
  let rtt_ns = if now_ns >= sent { now_ns - sent } else { 0L }
  let dial_at_ns = now_ns + rtt_ns / 2L
  let sync_msg : HolePunchMsg = {
    kind: HolePunchKind::Sync,
    obs_addrs: self.local_addrs,
  }
  (sync_msg, { rtt_ns, dial_at_ns, targets: self.remote_addrs, })
}

///|
/// Mark the relayed connection as successfully upgraded to a direct connection.
pub fn HolePuncher::mark_upgraded(self : HolePuncher) -> Unit {
  self.upgraded = true
}

///|
/// Whether the direct connection upgrade succeeded.
pub fn HolePuncher::is_upgraded(self : HolePuncher) -> Bool {
  self.upgraded
}
