///|
/// TCP + WS/WSS + Noise XX + Yamux transport adapter (bridges `@moonnet`).
#derive(Eq, Debug)
pub(all) struct TcpTransport {
  enable_ws : Bool
}

///|
/// Create a TCP transport adapter.
pub fn TcpTransport::new(enable_ws~ : Bool = true) -> TcpTransport {
  { enable_ws, }
}

///|
pub impl @swarm.Transport for TcpTransport with fn kind(_self) {
  @swarm.TransportKind::Tcp
}

///|
pub impl @swarm.Transport for TcpTransport with fn can_dial(self, addr) {
  let mut has_tcp = false
  let mut has_ws = false
  for p in addr.protocols {
    match p {
      @id.Protocol::Tcp(_) => has_tcp = true
      @id.Protocol::Ws | @id.Protocol::Wss => has_ws = true
      _ => ()
    }
  }
  has_tcp && (self.enable_ws || !has_ws)
}
