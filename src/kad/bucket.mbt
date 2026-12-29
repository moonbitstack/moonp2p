///|
/// Default Kademlia bucket size `k`.
pub let default_k : Int32 = 20

///|
/// Default Kademlia lookup concurrency `alpha`.
pub let default_alpha : Int32 = 3

///|
/// Errors raised by Kademlia wire encoding or record validation.
#derive(Eq, Debug)
pub(all) suberror KadError {
  Malformed(String)
  RejectedRecord(String)
}

///|
pub impl @moonward.ErrorClassified for KadError with fn error_class(_self) {
  @moonward.ErrorClass::Refused
}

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
/// Count leading zero bits in a byte slice.
pub fn leading_zero_bits(d : BytesView) -> Int32 {
  let mut bits = 0
  for i = 0; i < d.length(); i = i + 1 {
    let v = d[i].to_int()
    if v == 0 {
      bits = bits + 8
    } else {
      let mut mask = 128
      while v < mask {
        bits = bits + 1
        mask = mask / 2
      }
      return bits
    }
  }
  bits
}

///|
/// Compute the Kademlia bucket index in `[0, 255]` from XOR distance.
/// Equal keys map to bucket 0; maximal distance maps to bucket 255.
pub fn bucket_index(local_key : BytesView, remote_key : BytesView) -> Int32 {
  let lz = leading_zero_bits(xor_distance(local_key, remote_key)[:])
  if lz >= 256 {
    0
  } else {
    255 - lz
  }
}

///|
/// Outcome of inserting a peer into a Kademlia LRS k-bucket.
#derive(Eq, Debug)
pub(all) enum InsertResult {
  Inserted
  Updated
  Cached
  IgnoredSelf
}

///|
/// Single least-recently-seen (LRS) anti-sybil k-bucket with replacement cache.
/// When full, new arrivals go into `replacement` instead of evicting online incumbents.
pub struct KBucket {
  cap : Int32
  entries : Array[@id.PeerId]
  replacement : Array[@id.PeerId]
}

///|
/// Create an empty k-bucket with capacity `cap` (defaults to `k = 20`).
pub fn KBucket::new(cap~ : Int32 = default_k) -> KBucket {
  { cap, entries: [], replacement: [], }
}

///|
/// Insert or refresh a peer using LRS semantics (existing peer moves to MRU tail).
/// New peers when full are placed in `replacement` and NEVER evict incumbents.
pub fn KBucket::insert(self : KBucket, peer : @id.PeerId) -> InsertResult {
  let idx = self.entries.search(peer)
  match idx {
    Some(i) => {
      ignore(self.entries.remove(i))
      self.entries.push(peer)
      InsertResult::Updated
    }
    None =>
      if self.entries.length() < self.cap {
        self.entries.push(peer)
        InsertResult::Inserted
      } else {
        if !self.replacement.contains(peer) {
          self.replacement.push(peer)
        }
        InsertResult::Cached
      }
  }
}

///|
/// Remove an offline peer and promote the newest replacement cache candidate if present.
pub fn KBucket::evict(self : KBucket, peer : @id.PeerId) -> Bool {
  match self.entries.search(peer) {
    Some(i) => {
      ignore(self.entries.remove(i))
      if self.replacement.length() > 0 {
        let promoted = self.replacement.pop().unwrap()
        self.entries.push(promoted)
      }
      true
    }
    None => false
  }
}

///|
/// 256-bucket Kademlia XOR routing table.
pub struct RoutingTable {
  local_id : @id.PeerId
  k : Int32
  buckets : Array[KBucket]
}

///|
/// Create a 256-bucket routing table for `local_id`.
pub fn RoutingTable::new(
  local_id : @id.PeerId,
  k~ : Int32 = default_k,
) -> RoutingTable {
  let buckets : Array[KBucket] = []
  for _i = 0; _i < 256; _i = _i + 1 {
    buckets.push(KBucket::new(cap=k))
  }
  { local_id, k, buckets, }
}

///|
/// Insert a remote peer into its XOR distance k-bucket.
pub fn RoutingTable::insert(
  self : RoutingTable,
  peer : @id.PeerId,
) -> InsertResult {
  if peer == self.local_id {
    return InsertResult::IgnoredSelf
  }
  let idx = bucket_index(self.local_id.bytes()[:], peer.bytes()[:])
  self.buckets[idx].insert(peer)
}

///|
/// Remove an offline peer from its k-bucket.
pub fn RoutingTable::remove(self : RoutingTable, peer : @id.PeerId) -> Bool {
  if peer == self.local_id {
    return false
  }
  let idx = bucket_index(self.local_id.bytes()[:], peer.bytes()[:])
  self.buckets[idx].evict(peer)
}

///|
/// Total number of active peers across all 256 buckets.
pub fn RoutingTable::len(self : RoutingTable) -> Int32 {
  let mut total = 0
  for b in self.buckets {
    total = total + b.entries.length()
  }
  total
}

///|
/// Return up to `limit` peers closest to `target` by XOR distance.
pub fn RoutingTable::closest(
  self : RoutingTable,
  target : BytesView,
  limit : Int32,
) -> Array[@id.PeerId] {
  let scored : Array[(@id.PeerId, Bytes)] = []
  for b in self.buckets {
    for p in b.entries {
      scored.push((p, xor_distance(p.bytes()[:], target)))
    }
  }
  scored.sort_by(fn(a, b) { cmp_distance(a.1[:], b.1[:]) })
  let out : Array[@id.PeerId] = []
  for i = 0; i < scored.length() && i < limit; i = i + 1 {
    out.push(scored[i].0)
  }
  out
}

///|
/// Return the active bucket size for bucket `idx`.
pub fn RoutingTable::bucket_len(self : RoutingTable, idx : Int32) -> Int32 {
  if idx < 0 || idx >= 256 {
    return 0
  }
  self.buckets[idx].entries.length()
}

///|
/// Return the replacement cache size for bucket `idx`.
pub fn RoutingTable::cache_len(self : RoutingTable, idx : Int32) -> Int32 {
  if idx < 0 || idx >= 256 {
    return 0
  }
  self.buckets[idx].replacement.length()
}
