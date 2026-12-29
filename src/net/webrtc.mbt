///|
/// WebRTC-Direct (`/webrtc-direct`) transport adapter (bridges `@moonrtc`).
#derive(Eq, Debug)
pub(all) struct WebRtcTransport {}

///|
/// Create a WebRTC-Direct transport adapter.
pub fn WebRtcTransport::new() -> WebRtcTransport {
  WebRtcTransport::{ }
}

///|
pub impl @swarm.Transport for WebRtcTransport with fn kind(_self) {
  @swarm.TransportKind::WebRtc
}

///|
pub impl @swarm.Transport for WebRtcTransport with fn can_dial(_self, addr) {
  let mut has_udp = false
  let mut has_rtc = false
  for p in addr.protocols {
    match p {
      @id.Protocol::Udp(_) => has_udp = true
      @id.Protocol::WebRtcDirect => has_rtc = true
      _ => ()
    }
  }
  has_udp && has_rtc
}
