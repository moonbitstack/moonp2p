///|
/// Validation verdict returned by GossipSub message validators.
#derive(Eq, Debug)
pub(all) enum ValidationResult {
  Accept
  Reject
  Ignore
}

///|
/// A GossipSub message published on a topic.
#derive(Eq, Debug)
pub(all) struct GossipMessage {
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
/// GossipSub v1.1 & v1.2 control messages (including `PX` peer exchange and `IDONTWANT`).
#derive(Eq, Debug)
pub(all) enum ControlMsg {
  IHave(topic~ : String, message_ids~ : Array[Bytes])
  IWant(message_ids~ : Array[Bytes])
  Graft(topic~ : String)
  Prune(topic~ : String, peers~ : Array[@id.PeerId], backoff_ms~ : UInt64)
  IDontWant(message_ids~ : Array[Bytes])
}

///|
/// Batch RPC combining published messages and control frames.
#derive(Eq, Debug)
pub(all) struct GossipRpc {
  messages : Array[GossipMessage]
  controls : Array[ControlMsg]
}

///|
/// Create an empty `GossipRpc`.
pub fn GossipRpc::empty() -> GossipRpc {
  { messages: [], controls: [], }
}
