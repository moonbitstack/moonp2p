///|
/// Standard multistream-select 1.0 protocol identifier.
pub let protocol_multistream : String = "/multistream/1.0.0"

///|
/// Encode a single multistream-select message (uvarint length prefix + payload + `\n`).
pub fn encode_select_msg(msg : String) -> Bytes {
  let payload = @utf8.encode(msg)
  let buf = Buffer()
  @leb128.write(buf, (payload.length() + 1).to_uint64())
  buf.write_bytesview(payload[:])
  buf.write_byte(b'\n')
  buf.to_bytes()
}

///|
/// Decode a single multistream-select message, returning `(message, bytes_consumed)`.
pub fn decode_select_msg(
  wire : BytesView,
  at~ : Int32 = 0,
) -> (String, Int32) raise MuxError {
  let (len_u, used) = @leb128.decode(wire, at~) catch {
    _ => raise InvalidFrame("bad multistream varint")
  }
  let len = len_u.to_int()
  let start = at + used
  if len <= 0 || start + len > wire.length() {
    raise InvalidFrame("truncated multistream message")
  }
  if wire[start + len - 1] != b'\n' {
    raise InvalidFrame("multistream message missing newline")
  }
  let text = @utf8.decode(wire[start:start + len - 1]) catch {
    _ => raise InvalidFrame("invalid multistream utf8")
  }
  (text, used + len)
}

///|
/// Result of a multistream-select negotiation step.
#derive(Eq, Debug)
pub(all) enum SelectResult {
  Selected(String)
  Rejected
  List(Array[String])
}

///|
/// Stateless `/multistream/1.0.0` server-side round negotiator.
pub fn negotiate_round(
  supported : Array[String],
  proposed : String,
) -> (SelectResult, Bytes) {
  if proposed == "ls" {
    return (SelectResult::List(supported), encode_select_msg("na"))
  }
  if supported.contains(proposed) {
    (SelectResult::Selected(proposed), encode_select_msg(proposed))
  } else {
    (SelectResult::Rejected, encode_select_msg("na"))
  }
}

///|
/// Optimistic `V1Lazy` single-flight header + protocol proposal concatenation.
pub fn encode_lazy_proposal(proto : String) -> Bytes {
  let buf = Buffer()
  buf.write_bytesview(encode_select_msg(protocol_multistream)[:])
  buf.write_bytesview(encode_select_msg(proto)[:])
  buf.to_bytes()
}

///|
/// Decode and validate a `V1Lazy` proposal against `supported`.
pub fn accept_lazy_proposal(
  wire : BytesView,
  supported : Array[String],
) -> (SelectResult, Bytes) raise MuxError {
  let (hdr, used) = decode_select_msg(wire, at=0)
  if hdr != protocol_multistream {
    raise InvalidFrame("expected /multistream/1.0.0 header")
  }
  let (proto, _) = decode_select_msg(wire, at=used)
  let (res, reply) = negotiate_round(supported, proto)
  let buf = Buffer()
  buf.write_bytesview(encode_select_msg(protocol_multistream)[:])
  buf.write_bytesview(reply[:])
  (res, buf.to_bytes())
}

///|
/// Stateful multistream-select negotiator tracking chosen protocol.
pub struct ProtocolSelect {
  supported : Array[String]
  mut selected : String?
}

///|
/// Create a new multistream-select negotiator for `supported` protocols.
pub fn ProtocolSelect::new(supported : Array[String]) -> ProtocolSelect {
  { supported, selected: None, }
}

///|
/// Propose a protocol locally against `supported`, returning the wire frame.
pub fn ProtocolSelect::propose(self : ProtocolSelect, proto : String) -> Bytes {
  if self.supported.contains(proto) {
    self.selected = Some(proto)
  }
  encode_select_msg(proto)
}

///|
/// Handle an incoming decoded proposal on the responder side.
pub fn ProtocolSelect::handle(
  self : ProtocolSelect,
  proposed : String,
) -> (SelectResult, Bytes) {
  let (res, wire) = negotiate_round(self.supported, proposed)
  match res {
    Selected(p) => self.selected = Some(p)
    _ => ()
  }
  (res, wire)
}

///|
/// Return the negotiated protocol if selection succeeded.
pub fn ProtocolSelect::selected(self : ProtocolSelect) -> String? {
  self.selected
}
