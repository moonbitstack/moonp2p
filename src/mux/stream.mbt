///|
/// Lifecycle state of a multiplexed substream.
#derive(Eq, Debug)
pub(all) enum StreamState {
  Opening
  Open
  HalfClosedLocal
  HalfClosedRemote
  Closed
  Reset
}

///|
/// Uniform open contract unifying Yamux streams over TCP/Noise with native QUIC,
/// WebTransport, and WebRTC data-channel streams.
pub(open) trait StreamMuxer {
  fn is_initiator(Self) -> Bool
  fn open_stream(Self) -> UInt32 raise MuxError
  fn send(Self, UInt32, BytesView) -> Unit raise MuxError
  fn recv(Self, UInt32) -> Bytes?
  fn close_stream(Self, UInt32) -> Unit raise MuxError
  fn reset_stream(Self, UInt32) -> Unit
  fn window_of(Self, UInt32) -> Int32
}

///|
/// Adapt `YamuxConn` to the uniform `StreamMuxer` trait.
pub impl StreamMuxer for YamuxConn with fn is_initiator(self) {
  self.initiator
}

///|
pub impl StreamMuxer for YamuxConn with fn open_stream(self) {
  let (id, _) = self.open_outbound()
  id
}

///|
pub impl StreamMuxer for YamuxConn with fn send(self, stream_id, data) {
  ignore(self.send_data(stream_id, data))
}

///|
pub impl StreamMuxer for YamuxConn with fn recv(self, stream_id) {
  self.pop_data(stream_id)
}

///|
pub impl StreamMuxer for YamuxConn with fn close_stream(self, stream_id) {
  ignore(self.fin_stream(stream_id))
}

///|
pub impl StreamMuxer for YamuxConn with fn reset_stream(self, stream_id) {
  ignore(self.rst_stream(stream_id))
}

///|
pub impl StreamMuxer for YamuxConn with fn window_of(self, stream_id) {
  self.send_window_of(stream_id)
}
