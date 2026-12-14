///|
#derive(Eq, Debug)
pub struct GossipMessage {
  topic : String
  from : @id.PeerId
  seqno : UInt64
  data : Bytes
}

///|
pub fn GossipMessage::message_id(self : GossipMessage) -> Bytes {
  let buf = Buffer()
  buf.write_bytesview(self.from.bytes()[:])
  buf.write_bytesview(self.data[:])
  @sha2.hash(buf.to_bytes()[:], kind=@sha2.Kind::Sha256)
}

///|
pub struct GossipSub {
  local_id : @id.PeerId
  topics : Map[String, Bool]
  mesh : Map[String, Array[@id.PeerId]]
  seen : Map[Bytes, Bool]
}

///|
pub fn GossipSub::new(local_id : @id.PeerId) -> GossipSub {
  { local_id, topics: Map([]), mesh: Map([]), seen: Map([]), }
}

///|
pub fn GossipSub::subscribe(self : GossipSub, topic : String) -> Unit {
  self.topics[topic] = true
}

///|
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
