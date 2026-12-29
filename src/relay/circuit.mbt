///|
/// Circuit Relay v2 hop protocol identifier.
pub let protocol_relay_hop : String = "/libp2p/circuit/relay/0.2.0/hop"

///|
/// Circuit Relay v2 stop protocol identifier.
pub let protocol_relay_stop : String = "/libp2p/circuit/relay/0.2.0/stop"

///|
/// Errors raised by Circuit Relay v2 and DCUtR state machines.
#derive(Eq, Debug)
pub(all) suberror RelayError {
  Malformed(String)
  LimitExceeded(String)
  NoReservation(String)
  PermissionDenied(String)
}

///|
pub impl @moonward.ErrorClassified for RelayError with fn error_class(self) {
  match self {
    Malformed(_) | NoReservation(_) | PermissionDenied(_) =>
      @moonward.ErrorClass::Refused
    LimitExceeded(_) => @moonward.ErrorClass::Exceeded
  }
}

///|
/// Status codes for Circuit Relay v2 hop and stop responses.
#derive(Eq, Debug)
pub(all) enum RelayStatus {
  Ok
  ReservationRefused
  ResourceLimitExceeded
  PermissionDenied
  ConnectionFailed
  NoReservation
  MalformedMessage
  UnexpectedMessage
}

///|
fn RelayStatus::code(self : RelayStatus) -> Int32 {
  match self {
    Ok => 100
    ReservationRefused => 200
    ResourceLimitExceeded => 201
    PermissionDenied => 202
    ConnectionFailed => 203
    NoReservation => 204
    MalformedMessage => 400
    UnexpectedMessage => 401
  }
}

///|
fn RelayStatus::from_code(c : Int32) -> RelayStatus {
  match c {
    100 => RelayStatus::Ok
    200 => RelayStatus::ReservationRefused
    201 => RelayStatus::ResourceLimitExceeded
    202 => RelayStatus::PermissionDenied
    203 => RelayStatus::ConnectionFailed
    204 => RelayStatus::NoReservation
    400 => RelayStatus::MalformedMessage
    _ => RelayStatus::UnexpectedMessage
  }
}

///|
/// Hard per-connection limits enforced by a Circuit Relay v2 server.
#derive(Eq, Debug)
pub(all) struct RelayLimit {
  duration_ms : UInt64
  data_bytes : UInt64
}

///|
/// Reservation slot granted by a Circuit Relay v2 hop server.
#derive(Eq, Debug)
pub(all) struct Reservation {
  peer : @id.PeerId
  relay_addrs : Array[@id.Multiaddr]
  expire_ms : UInt64
  voucher : Bytes
  limit : RelayLimit
}

///|
/// Encode a `RelayLimit` using protobuf wire bytes.
pub fn RelayLimit::encode(self : RelayLimit) -> Bytes {
  let w = @wire.Writer::new()
  w.uint64(1, self.duration_ms)
  w.uint64(2, self.data_bytes)
  w.to_bytes()
}

///|
/// Decode a `RelayLimit` from protobuf wire bytes.
pub fn RelayLimit::decode(raw : BytesView) -> RelayLimit raise RelayError {
  let r = @wire.ViewReader::new(raw)
  let mut duration_ms = 0UL
  let mut data_bytes = 0UL
  while !r.eof() {
    let (field, wt) = r.read_tag() catch {
      _ => raise Malformed("bad relay limit tag")
    }
    match (field, wt) {
      (1, @wire.WireType::Varint) =>
        duration_ms = r.read_uint64() catch {
          _ => raise Malformed("bad duration_ms")
        }
      (2, @wire.WireType::Varint) =>
        data_bytes = r.read_uint64() catch {
          _ => raise Malformed("bad data_bytes")
        }
      _ => r.skip(wt) catch { _ => raise Malformed("bad relay limit field") }
    }
  }
  { duration_ms, data_bytes, }
}

///|
/// Circuit Relay v2 hop server managing reservations and per-circuit byte/duration quotas.
pub struct RelayHop {
  default_limit : RelayLimit
  ttl_ms : UInt64
  reservations : Map[String, Reservation]
  used_bytes : Map[String, UInt64]
  started_ms : Map[String, UInt64]
}

///|
/// Create a new Circuit Relay v2 hop server.
pub fn RelayHop::new(
  default_limit~ : RelayLimit = { duration_ms: 120000UL, data_bytes: 131072UL, },
  ttl_ms~ : UInt64 = 3600000UL,
) -> RelayHop {
  {
    default_limit,
    ttl_ms,
    reservations: Map([]),
    used_bytes: Map([]),
    started_ms: Map([]),
  }
}

///|
/// Grant a reservation slot (`RESERVE`) to `peer` with a signed voucher blob.
pub fn RelayHop::reserve(
  self : RelayHop,
  peer : @id.PeerId,
  relay_addrs : Array[@id.Multiaddr],
  voucher : Bytes,
  now_ms : UInt64,
) -> (RelayStatus, Reservation) {
  let res : Reservation = {
    peer,
    relay_addrs,
    expire_ms: now_ms + self.ttl_ms,
    voucher,
    limit: self.default_limit,
  }
  self.reservations[peer.to_base58()] = res
  (RelayStatus::Ok, res)
}

///|
/// Open a relayed circuit from `src` to `dst` if `dst` holds an active reservation.
pub fn RelayHop::connect(
  self : RelayHop,
  src : @id.PeerId,
  dst : @id.PeerId,
  now_ms : UInt64,
) -> RelayStatus {
  let dkey = dst.to_base58()
  match self.reservations.get(dkey) {
    None => RelayStatus::NoReservation
    Some(res) =>
      if now_ms > res.expire_ms {
        self.reservations.remove(dkey)
        RelayStatus::NoReservation
      } else {
        let ckey = src.to_base58() + "->" + dkey
        self.used_bytes[ckey] = 0UL
        self.started_ms[ckey] = now_ms
        RelayStatus::Ok
      }
  }
}

///|
/// Account forwarded bytes and elapsed duration against the circuit quota.
/// Returns `ResourceLimitExceeded` when either quota is exhausted.
pub fn RelayHop::forward(
  self : RelayHop,
  src : @id.PeerId,
  dst : @id.PeerId,
  bytes : UInt64,
  now_ms : UInt64,
) -> RelayStatus {
  let dkey = dst.to_base58()
  let res = match self.reservations.get(dkey) {
    Some(r) => r
    None => return RelayStatus::NoReservation
  }
  let ckey = src.to_base58() + "->" + dkey
  let start = match self.started_ms.get(ckey) {
    Some(t) => t
    None => return RelayStatus::ConnectionFailed
  }
  let elapsed = if now_ms >= start { now_ms - start } else { 0UL }
  let used = self.used_bytes.get(ckey).unwrap_or(0UL)
  if elapsed > res.limit.duration_ms || used + bytes > res.limit.data_bytes {
    self.used_bytes.remove(ckey)
    self.started_ms.remove(ckey)
    return RelayStatus::ResourceLimitExceeded
  }
  self.used_bytes[ckey] = used + bytes
  RelayStatus::Ok
}

///|
/// Encode a compact status code response frame for hop/stop.
pub fn encode_relay_status(status : RelayStatus) -> Bytes {
  let w = @wire.Writer::new()
  w.int32(3, status.code())
  w.to_bytes()
}

///|
/// Decode a status code response frame for hop/stop.
pub fn decode_relay_status(raw : BytesView) -> RelayStatus raise RelayError {
  let r = @wire.ViewReader::new(raw)
  let mut code = 400
  while !r.eof() {
    let (field, wt) = r.read_tag() catch {
      _ => raise Malformed("bad relay status tag")
    }
    match (field, wt) {
      (3, @wire.WireType::Varint) =>
        code = r.read_int32() catch { _ => raise Malformed("bad status code") }
      _ => r.skip(wt) catch { _ => raise Malformed("bad relay status field") }
    }
  }
  RelayStatus::from_code(code)
}
