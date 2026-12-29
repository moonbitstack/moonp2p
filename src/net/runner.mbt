///|
/// Unified multi-transport Swarm runtime implementing `@moonsync.Closable`
/// and `@moonsync.AsyncClosable` for safe structured shutdown.
pub struct SwarmRunner {
  swarm : @swarm.Swarm
  mut closed : Bool
}

///|
/// Create a `SwarmRunner` registering TCP/WS, QUIC v1/WebTransport, and WebRTC-Direct transports.
pub fn SwarmRunner::new(
  local_id : @id.PeerId,
  config~ : @swarm.SwarmConfig = @swarm.SwarmConfig::default(),
) -> SwarmRunner {
  let sw = @swarm.Swarm::new(local_id, config~)
  sw.register_transport(TcpTransport::new())
  sw.register_transport(QuicTransport::new())
  sw.register_transport(WebRtcTransport::new())
  { swarm: sw, closed: false, }
}

///|
/// Select the transport family capable of dialing `addr`.
pub fn SwarmRunner::select_transport(
  self : SwarmRunner,
  addr : @id.Multiaddr,
) -> @swarm.TransportKind? {
  if self.closed {
    return None
  }
  self.swarm.select_transport(addr)
}

///|
/// Whether this runner has been closed.
pub fn SwarmRunner::is_closed(self : SwarmRunner) -> Bool {
  self.closed
}

///|
pub impl @moonsync.Closable for SwarmRunner with fn close_sync(self) {
  self.closed = true
}

///|
pub impl @moonsync.AsyncClosable for SwarmRunner with fn close_async(self) {
  self.closed = true
}
