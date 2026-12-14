///|
pub fn keypair_from_seed(seed32 : BytesView) -> @id.Keypair {
  @id.Keypair::from_seed(seed32)
}

///|
pub fn parse_multiaddr(s : StringView) -> @id.Multiaddr raise @id.IdError {
  @id.Multiaddr::parse(s)
}

///|
pub fn swarm(local_id : @id.PeerId) -> @swarm.Swarm {
  @swarm.Swarm::new(local_id)
}

///|
pub fn kad(local_id : @id.PeerId) -> @kad.KadTable {
  @kad.KadTable::new(local_id)
}

///|
pub fn gossipsub(local_id : @id.PeerId) -> @pubsub.GossipSub {
  @pubsub.GossipSub::new(local_id)
}
