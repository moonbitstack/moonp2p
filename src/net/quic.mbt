///|
/// QUIC v1 + WebTransport (`/webtransport/certhash/...`) adapter (bridges `@moonquic`).
#derive(Eq, Debug)
pub(all) struct QuicTransport {
  enable_webtransport : Bool
}

///|
/// Create a QUIC v1 / WebTransport adapter.
pub fn QuicTransport::new(enable_webtransport~ : Bool = true) -> QuicTransport {
  { enable_webtransport, }
}

///|
pub impl @swarm.Transport for QuicTransport with fn kind(_self) {
  @swarm.TransportKind::Quic
}

///|
pub impl @swarm.Transport for QuicTransport with fn can_dial(self, addr) {
  let mut has_udp = false
  let mut has_quic = false
  let mut has_wt = false
  for p in addr.protocols {
    match p {
      @id.Protocol::Udp(_) => has_udp = true
      @id.Protocol::QuicV1 => has_quic = true
      @id.Protocol::WebTransport => has_wt = true
      _ => ()
    }
  }
  has_udp && has_quic && (self.enable_webtransport || !has_wt)
}
