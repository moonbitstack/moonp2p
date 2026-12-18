///|
/// Create an Ed25519 keypair from a 32-byte seed.
pub fn keypair_from_seed(seed32 : BytesView) -> @id.Keypair {
  @id.Keypair::from_seed(seed32)
}

///|
/// Parse a slash-delimited multiaddr string.
pub fn parse_multiaddr(s : StringView) -> @id.Multiaddr raise @id.IdError {
  @id.Multiaddr::parse(s)
}

///|
/// Create an empty Swarm for the given local PeerId.
pub fn swarm(local_id : @id.PeerId) -> @swarm.Swarm {
  @swarm.Swarm::new(local_id)
}

///|
/// Create an empty Kademlia routing table for the given local PeerId.
pub fn kad(local_id : @id.PeerId) -> @kad.KadTable {
  @kad.KadTable::new(local_id)
}

///|
/// Create an empty GossipSub node for the given local PeerId.
pub fn gossipsub(local_id : @id.PeerId) -> @pubsub.GossipSub {
  @pubsub.GossipSub::new(local_id)
}
