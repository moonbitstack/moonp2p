///|
/// Errors from Yamux framing, stream flow control, multistream, Noise, and TLS auth.
#derive(Eq, Debug)
pub(all) suberror MuxError {
  InvalidFrame(String)
  NoiseError(String)
  StreamClosed(UInt32)
  WindowExceeded(UInt32)
  GoAwayReceived(UInt32)
}

///|
pub impl @moonward.ErrorClassified for MuxError with fn error_class(self) {
  match self {
    InvalidFrame(_) | NoiseError(_) => @moonward.ErrorClass::Refused
    WindowExceeded(_) => @moonward.ErrorClass::Exceeded
    StreamClosed(_) | GoAwayReceived(_) => @moonward.ErrorClass::Broken
  }
}

///|
/// Yamux v0 default initial stream flow-control window (256 KiB).
pub let yamux_initial_window : Int32 = 262144

///|
/// Yamux flag bits.
pub let yamux_syn : Int32 = 0x1

///|
pub let yamux_ack : Int32 = 0x2

///|
pub let yamux_fin : Int32 = 0x4

///|
pub let yamux_rst : Int32 = 0x8

///|
/// Yamux frame types.
#derive(Eq, Debug)
pub(all) enum YamuxType {
  Data
  WindowUpdate
  Ping
  GoAway
}

///|
/// Yamux v0 frame with a 12-byte header and payload.
#derive(Eq, Debug)
pub(all) struct YamuxFrame {
  version : Int32
  frame_type : YamuxType
  flags : Int32
  stream_id : UInt32
  payload : Bytes
}

///|
/// Encode a Yamux frame into binary wire bytes.
pub fn encode_yamux(frame : YamuxFrame) -> Bytes {
  let buf = Buffer()
  buf.write_byte(frame.version.to_byte())
  let tbyte : Byte = match frame.frame_type {
    Data => b'\x00'
    WindowUpdate => b'\x01'
    Ping => b'\x02'
    GoAway => b'\x03'
  }
  buf.write_byte(tbyte)
  @fixed.write_u16(buf, frame.flags, order=@fixed.Order::Big)
  @fixed.write_u32(buf, frame.stream_id, order=@fixed.Order::Big)
  @fixed.write_u32(
    buf,
    frame.payload.length().reinterpret_as_uint(),
    order=@fixed.Order::Big,
  )
  buf.write_bytesview(frame.payload[:])
  buf.to_bytes()
}

///|
/// Decode and validate a Yamux frame from bytes.
pub fn decode_yamux(bs : BytesView) -> YamuxFrame raise MuxError {
  if bs.length() < 12 {
    raise InvalidFrame("yamux header < 12 bytes")
  }
  let version = bs[0].to_int()
  let frame_type = match bs[1] {
    b'\x00' => YamuxType::Data
    b'\x01' => YamuxType::WindowUpdate
    b'\x02' => YamuxType::Ping
    b'\x03' => YamuxType::GoAway
    _ => raise InvalidFrame("unknown yamux frame type")
  }
  let flags = @fixed.read_u16(bs, at=2, order=@fixed.Order::Big).unwrap_or(0)
  let stream_id = @fixed.read_u32(bs, at=4, order=@fixed.Order::Big).unwrap_or(
    0U,
  )
  let len = @fixed.read_u32(bs, at=8, order=@fixed.Order::Big)
    .unwrap_or(0U)
    .reinterpret_as_int()
  if len < 0 || 12 + len > bs.length() {
    raise InvalidFrame("yamux payload truncated")
  }
  {
    version,
    frame_type,
    flags,
    stream_id,
    payload: bs[12:12 + len].to_owned(),
  }
}
