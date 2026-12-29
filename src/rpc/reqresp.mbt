///|
/// Errors raised by `RequestResponse` RPC and Bitswap 1.2.0 engines.
#derive(Eq, Debug)
pub(all) suberror RpcError {
  Malformed(String)
  LimitExceeded(String)
  Timeout(UInt64)
  NotFound(String)
}

///|
pub impl @moonward.ErrorClassified for RpcError with fn error_class(self) {
  match self {
    Malformed(_) | NotFound(_) => @moonward.ErrorClass::Refused
    LimitExceeded(_) => @moonward.ErrorClass::Exceeded
    Timeout(_) => @moonward.ErrorClass::Broken
  }
}

///|
/// Open wire-level serialization contract for custom `RequestResponse` protocols.
pub(open) trait RpcCodec {
  fn protocol(Self) -> String
  fn encode_req(Self, BytesView) -> Bytes
  fn decode_req(Self, BytesView) -> Bytes raise RpcError
  fn encode_resp(Self, BytesView) -> Bytes
  fn decode_resp(Self, BytesView) -> Bytes raise RpcError
}

///|
/// Metadata tracked for an in-flight outbound RPC request.
#derive(Eq, Debug)
pub(all) struct PendingRequest {
  id : UInt64
  peer : @id.PeerId
  deadline_ms : UInt64
}

///|
/// Generic bounded-concurrency request-response RPC manager with explicit timeout tracking.
pub struct RequestResponse[Req, Resp] {
  proto : String
  encode_req_fn : (Req) -> Bytes
  decode_resp_fn : (BytesView) -> Resp raise RpcError
  timeout_ms : UInt64
  max_concurrent : Int32
  mut next_id : UInt64
  pending : Map[UInt64, PendingRequest]
}

///|
/// Create a typed `RequestResponse[Req, Resp]` manager with explicit encoder/decoder closures.
pub fn[Req, Resp] RequestResponse::new(
  protocol : String,
  encode_req : (Req) -> Bytes,
  decode_resp : (BytesView) -> Resp raise RpcError,
  timeout_ms~ : UInt64 = 10000UL,
  max_concurrent~ : Int32 = 64,
) -> RequestResponse[Req, Resp] {
  {
    proto: protocol,
    encode_req_fn: encode_req,
    decode_resp_fn: decode_resp,
    timeout_ms,
    max_concurrent,
    next_id: 1UL,
    pending: Map([]),
  }
}

///|
/// Create a byte-oriented `RequestResponse` manager backed by an open `RpcCodec`.
pub fn RequestResponse::from_codec(
  codec : &RpcCodec,
  timeout_ms~ : UInt64 = 10000UL,
  max_concurrent~ : Int32 = 64,
) -> RequestResponse[Bytes, Bytes] {
  RequestResponse::new(
    codec.protocol(),
    req => codec.encode_req(req[:]),
    raw => codec.decode_resp(raw),
    timeout_ms~,
    max_concurrent~,
  )
}

///|
/// Encode an outbound request and register it under explicit monotonic clock `now_ms`.
pub fn[Req, Resp] RequestResponse::send_request(
  self : RequestResponse[Req, Resp],
  peer : @id.PeerId,
  req : Req,
  now_ms : UInt64,
) -> (UInt64, Bytes) raise RpcError {
  if self.pending.length() >= self.max_concurrent {
    raise LimitExceeded("max concurrent requests exceeded")
  }
  let id = self.next_id
  self.next_id = self.next_id + 1UL
  self.pending[id] = { id, peer, deadline_ms: now_ms + self.timeout_ms, }
  (id, (self.encode_req_fn)(req))
}

///|
/// Decode and complete an inbound response for `id`.
pub fn[Req, Resp] RequestResponse::receive_response(
  self : RequestResponse[Req, Resp],
  id : UInt64,
  wire : BytesView,
) -> Resp raise RpcError {
  match self.pending.get(id) {
    Some(_) => {
      self.pending.remove(id)
      (self.decode_resp_fn)(wire)
    }
    None => raise NotFound("unknown request id")
  }
}

///|
/// Sweep and return all request IDs whose deadlines elapsed at `now_ms`.
pub fn[Req, Resp] RequestResponse::expire_timeouts(
  self : RequestResponse[Req, Resp],
  now_ms : UInt64,
) -> Array[UInt64] {
  let expired : Array[UInt64] = []
  for id, p in self.pending {
    if now_ms >= p.deadline_ms {
      expired.push(id)
    }
  }
  for id in expired {
    self.pending.remove(id)
  }
  expired
}

///|
/// Number of currently in-flight outbound requests.
pub fn[Req, Resp] RequestResponse::in_flight(
  self : RequestResponse[Req, Resp],
) -> Int32 {
  self.pending.length()
}

///|
/// Protocol identifier advertised for this RPC service.
pub fn[Req, Resp] RequestResponse::protocol(
  self : RequestResponse[Req, Resp],
) -> String {
  self.proto
}
