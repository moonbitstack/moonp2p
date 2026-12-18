///|
/// XOR two keys byte by byte over the shorter length.
pub fn xor_distance(a : BytesView, b : BytesView) -> Bytes {
  let n = if a.length() < b.length() { a.length() } else { b.length() }
  let buf = Buffer()
  for i = 0; i < n; i = i + 1 {
    buf.write_byte((a[i].to_int() ^ b[i].to_int()).to_byte())
  }
  buf.to_bytes()
}

///|
/// Compare two distances lexicographically, returning -1, 0 or 1.
pub fn cmp_distance(d1 : BytesView, d2 : BytesView) -> Int32 {
  let n = if d1.length() < d2.length() { d1.length() } else { d2.length() }
  for i = 0; i < n; i = i + 1 {
    let b1 = d1[i].to_int()
    let b2 = d2[i].to_int()
    if b1 < b2 {
      return -1
    }
    if b1 > b2 {
      return 1
    }
  }
  0
}

///|
/// Kademlia routing table and local record store.
pub struct KadTable {
  local_id : @id.PeerId
  peers : Array[@id.PeerId]
  records : Map[String, Bytes]
}

///|
/// Create an empty table for the local PeerId.
pub fn KadTable::new(local_id : @id.PeerId) -> KadTable {
  { local_id, peers: [], records: Map([]), }
}

///|
/// Insert a remote peer id when it is new and not the local id.
pub fn KadTable::add_peer(self : KadTable, peer : @id.PeerId) -> Unit {
  if peer != self.local_id && !self.peers.contains(peer) {
    self.peers.push(peer)
  }
}

///|
/// Return up to k peers sorted by XOR distance to target.
pub fn KadTable::closest_peers(
  self : KadTable,
  target : BytesView,
  k : Int32,
) -> Array[@id.PeerId] {
  let scored : Array[(@id.PeerId, Bytes)] = self.peers.map(fn(p) {
    (p, xor_distance(p.bytes()[:], target))
  })
  scored.sort_by(fn(a, b) { cmp_distance(a.1[:], b.1[:]) })
  let out : Array[@id.PeerId] = []
  for i = 0; i < scored.length() && i < k; i = i + 1 {
    out.push(scored[i].0)
  }
  out
}

///|
/// Store a record under a string key.
pub fn KadTable::put_record(
  self : KadTable,
  key : String,
  value : Bytes,
) -> Unit {
  self.records[key] = value
}

///|
/// Look up a stored record by key.
pub fn KadTable::get_record(self : KadTable, key : String) -> Bytes? {
  self.records.get(key)
}
