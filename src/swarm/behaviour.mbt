///|
/// Action emitted by a `NetworkBehaviour` for the Swarm host to execute.
#derive(Eq, Debug)
pub(all) enum SwarmAction {
  Dial(@id.PeerId, @id.Multiaddr)
  SendStream(peer~ : @id.PeerId, protocol~ : String, payload~ : Bytes)
  ClosePeer(@id.PeerId)
  ReportExternal(@id.Multiaddr)
}

///|
/// Open plugin contract analogous to `rust-libp2p-swarm`'s `NetworkBehaviour`.
/// Custom protocols implement this trait to attach to a `Swarm` without modifying core code.
pub(open) trait NetworkBehaviour {
  fn protocols(Self) -> Array[String]
  fn on_connected(Self, @id.PeerId, @id.Multiaddr) -> Unit
  fn on_disconnected(Self, @id.PeerId) -> Unit
  fn on_stream(Self, @id.PeerId, String, BytesView) -> Bytes?
  fn poll(Self, UInt64) -> Array[SwarmAction]
}
