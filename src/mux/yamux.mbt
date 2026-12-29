///|
/// Per-stream state tracked by `YamuxConn`.
#derive(Eq, Debug)
pub(all) struct YamuxStreamState {
  mut state : StreamState
  mut send_window : Int32
  mut recv_window : Int32
  inbox : Array[Bytes]
}

///|
/// Stateful Yamux v0 multiplexer supporting odd/even stream IDs, half-close,
/// per-stream 256 KiB flow-control windows, Ping, and GoAway draining.
pub struct YamuxConn {
  initiator : Bool
  mut next_id : UInt32
  mut go_away_code : UInt32?
  streams : Map[UInt32, YamuxStreamState]
}

///|
/// Create a new Yamux connection (initiator allocates odd IDs; responder allocates even IDs).
pub fn YamuxConn::new(initiator : Bool) -> YamuxConn {
  {
    initiator,
    next_id: if initiator {
      1U
    } else {
      2U
    },
    go_away_code: None,
    streams: Map([]),
  }
}

///|
fn YamuxConn::get_or_open(
  self : YamuxConn,
  id : UInt32,
  flags : Int32,
) -> YamuxStreamState {
  match self.streams.get(id) {
    Some(s) => s
    None => {
      let s : YamuxStreamState = {
        state: if (flags & yamux_syn) != 0 {
          StreamState::Open
        } else {
          StreamState::Opening
        },
        send_window: yamux_initial_window,
        recv_window: yamux_initial_window,
        inbox: [],
      }
      self.streams[id] = s
      s
    }
  }
}

///|
/// Open a new outbound stream, returning `(stream_id, syn_window_update_frame)`.
pub fn YamuxConn::open_outbound(
  self : YamuxConn,
) -> (UInt32, YamuxFrame) raise MuxError {
  match self.go_away_code {
    Some(c) => raise GoAwayReceived(c)
    None => ()
  }
  let id = self.next_id
  self.next_id = self.next_id + 2U
  self.streams[id] = {
    state: StreamState::Open,
    send_window: yamux_initial_window,
    recv_window: yamux_initial_window,
    inbox: [],
  }
  let frame : YamuxFrame = {
    version: 0,
    frame_type: YamuxType::WindowUpdate,
    flags: yamux_syn,
    stream_id: id,
    payload: b"",
  }
  (id, frame)
}

///|
/// Build a DATA frame if the stream is open and has sufficient send window.
pub fn YamuxConn::send_data(
  self : YamuxConn,
  stream_id : UInt32,
  data : BytesView,
) -> YamuxFrame raise MuxError {
  let s = match self.streams.get(stream_id) {
    Some(st) => st
    None => raise StreamClosed(stream_id)
  }
  if s.state == StreamState::Closed || s.state == StreamState::Reset {
    raise StreamClosed(stream_id)
  }
  if data.length() > s.send_window {
    raise WindowExceeded(stream_id)
  }
  s.send_window = s.send_window - data.length()
  {
    version: 0,
    frame_type: YamuxType::Data,
    flags: 0,
    stream_id,
    payload: data.to_owned(),
  }
}

///|
/// Emit a WindowUpdate frame returning `delta` bytes of receive credit to the peer.
pub fn YamuxConn::grant_window(
  self : YamuxConn,
  stream_id : UInt32,
  delta : Int32,
) -> YamuxFrame raise MuxError {
  let s = match self.streams.get(stream_id) {
    Some(st) => st
    None => raise StreamClosed(stream_id)
  }
  if delta > 0 {
    s.recv_window = s.recv_window + delta
  }
  let buf = Buffer()
  @fixed.write_u32(buf, delta.reinterpret_as_uint(), order=@fixed.Order::Big)
  {
    version: 0,
    frame_type: YamuxType::WindowUpdate,
    flags: 0,
    stream_id,
    payload: buf.to_bytes(),
  }
}

///|
/// Process an incoming Yamux frame and update stream state / windows.
pub fn YamuxConn::ingest(
  self : YamuxConn,
  frame : YamuxFrame,
) -> Unit raise MuxError {
  match frame.frame_type {
    GoAway => {
      self.go_away_code = Some(frame.stream_id)
      return
    }
    Ping => return
    WindowUpdate => {
      let s = self.get_or_open(frame.stream_id, frame.flags)
      if (frame.flags & yamux_ack) != 0 {
        s.state = StreamState::Open
      }
      if frame.payload.length() >= 4 {
        let delta = @fixed.read_u32(
            frame.payload[:],
            at=0,
            order=@fixed.Order::Big,
          )
          .unwrap_or(0U)
          .reinterpret_as_int()
        if delta > 0 {
          s.send_window = s.send_window + delta
        }
      }
      if (frame.flags & yamux_fin) != 0 {
        s.state = if s.state == StreamState::HalfClosedLocal {
          StreamState::Closed
        } else {
          StreamState::HalfClosedRemote
        }
      }
      if (frame.flags & yamux_rst) != 0 {
        s.state = StreamState::Reset
      }
    }
    Data => {
      let s = self.get_or_open(frame.stream_id, frame.flags)
      if frame.payload.length() > s.recv_window {
        raise WindowExceeded(frame.stream_id)
      }
      s.recv_window = s.recv_window - frame.payload.length()
      if frame.payload.length() > 0 {
        s.inbox.push(frame.payload)
      }
      if (frame.flags & yamux_fin) != 0 {
        s.state = if s.state == StreamState::HalfClosedLocal {
          StreamState::Closed
        } else {
          StreamState::HalfClosedRemote
        }
      }
      if (frame.flags & yamux_rst) != 0 {
        s.state = StreamState::Reset
      }
    }
  }
}

///|
/// Build a half-close FIN frame for `stream_id`.
pub fn YamuxConn::fin_stream(
  self : YamuxConn,
  stream_id : UInt32,
) -> YamuxFrame raise MuxError {
  let s = match self.streams.get(stream_id) {
    Some(st) => st
    None => raise StreamClosed(stream_id)
  }
  s.state = if s.state == StreamState::HalfClosedRemote {
    StreamState::Closed
  } else {
    StreamState::HalfClosedLocal
  }
  {
    version: 0,
    frame_type: YamuxType::Data,
    flags: yamux_fin,
    stream_id,
    payload: b"",
  }
}

///|
/// Build a reset RST frame for `stream_id`.
pub fn YamuxConn::rst_stream(
  self : YamuxConn,
  stream_id : UInt32,
) -> YamuxFrame {
  match self.streams.get(stream_id) {
    Some(s) => s.state = StreamState::Reset
    None => ()
  }
  {
    version: 0,
    frame_type: YamuxType::WindowUpdate,
    flags: yamux_rst,
    stream_id,
    payload: b"",
  }
}

///|
/// Build a GoAway frame to drain the session cleanly.
pub fn YamuxConn::go_away(self : YamuxConn, code : UInt32) -> YamuxFrame {
  self.go_away_code = Some(code)
  {
    version: 0,
    frame_type: YamuxType::GoAway,
    flags: 0,
    stream_id: code,
    payload: b"",
  }
}

///|
/// Pop the next buffered data chunk for `stream_id`, if any.
pub fn YamuxConn::pop_data(self : YamuxConn, stream_id : UInt32) -> Bytes? {
  match self.streams.get(stream_id) {
    Some(s) => if s.inbox.length() > 0 { Some(s.inbox.remove(0)) } else { None }
    None => None
  }
}

///|
/// Query the remaining send window for `stream_id`.
pub fn YamuxConn::send_window_of(self : YamuxConn, stream_id : UInt32) -> Int32 {
  match self.streams.get(stream_id) {
    Some(s) => s.send_window
    None => 0
  }
}

///|
/// Query the lifecycle state of `stream_id`.
pub fn YamuxConn::state_of(
  self : YamuxConn,
  stream_id : UInt32,
) -> StreamState? {
  match self.streams.get(stream_id) {
    Some(s) => Some(s.state)
    None => None
  }
}

///|
/// Whether this side is the Yamux initiator.
pub fn YamuxConn::is_initiator(self : YamuxConn) -> Bool {
  self.initiator
}
