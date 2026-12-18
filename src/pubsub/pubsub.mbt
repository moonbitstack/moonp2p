///|
/// A GossipSub message published on a topic.
#derive(Eq, Debug)
pub struct GossipMessage {
  topic : String
  from : @id.PeerId
  seqno : UInt64
  data : Bytes
}

///|
/// SHA-256 id computed over the sender multihash and payload.
pub fn GossipMessage::message_id(self : GossipMessage) -> Bytes {
  let buf = Buffer()
  buf.write_bytesview(self.from.bytes()[:])
  buf.write_bytesview(self.data[:])
  @sha2.hash(buf.to_bytes()[:], kind=@sha2.Kind::Sha256)
}

///|
/// GossipSub v1.1 topic and mesh state for one node.
pub struct GossipSub {
  local_id : @id.PeerId
  topics : Map[String, Bool]
  mesh : Map[String, Array[@id.PeerId]]
  seen : Map[Bytes, Bool]
}

///|
/// Create a node for the local PeerId.
pub fn GossipSub::new(local_id : @id.PeerId) -> GossipSub {
  { local_id, topics: Map([]), mesh: Map([]), seen: Map([]), }
}

///|
/// Join a topic so incoming messages on it are accepted.
pub fn GossipSub::subscribe(self : GossipSub, topic : String) -> Unit {
  self.topics[topic] = true
}

///|
/// Add a peer to the topic mesh.
pub fn GossipSub::graft(
  self : GossipSub,
  topic : String,
  peer : @id.PeerId,
) -> Unit {
  let peers = self.mesh.get(topic).unwrap_or([])
  if !peers.contains(peer) {
    peers.push(peer)
  }
  self.mesh[topic] = peers
}

///|
/// Remove a peer from the topic mesh.
pub fn GossipSub::prune(
  self : GossipSub,
  topic : String,
  peer : @id.PeerId,
) -> Unit {
  match self.mesh.get(topic) {
    Some(peers) => self.mesh[topic] = peers.filter(fn(p) { p != peer })
    None => ()
  }
}

///|
/// Create a message and return the current mesh targets.
pub fn GossipSub::publish(
  self : GossipSub,
  topic : String,
  seqno : UInt64,
  data : Bytes,
) -> (GossipMessage, Array[@id.PeerId]) {
  let msg : GossipMessage = { topic, from: self.local_id, seqno, data, }
  let mid = msg.message_id()
  self.seen[mid] = true
  let targets = self.mesh.get(topic).unwrap_or([])
  (msg, targets)
}

///|
/// Accept a message once per id while subscribed; duplicates and unknown topics return false.
pub fn GossipSub::receive(self : GossipSub, msg : GossipMessage) -> Bool {
  if !self.topics.get(msg.topic).unwrap_or(false) {
    return false
  }
  let mid = msg.message_id()
  if self.seen.get(mid).unwrap_or(false) {
    return false
  }
  self.seen[mid] = true
  true
}
