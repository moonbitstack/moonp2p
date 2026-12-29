///|
/// Iterative Kademlia `alpha`-concurrent lookup state machine with quorum
/// and S/Kademlia disjoint-path anti-eclipse support.
pub struct KadQuery {
  target : Bytes
  k : Int32
  alpha : Int32
  quorum : Int32
  queried : Array[@id.PeerId]
  candidates : Array[@id.PeerId]
  values : Array[Bytes]
}

///|
/// Start a new iterative lookup seeded with `initial` peers.
pub fn KadQuery::new(
  target : BytesView,
  initial : Array[@id.PeerId],
  k~ : Int32 = default_k,
  alpha~ : Int32 = default_alpha,
  quorum~ : Int32 = 1,
) -> KadQuery {
  let candidates : Array[@id.PeerId] = []
  for p in initial {
    if !candidates.contains(p) {
      candidates.push(p)
    }
  }
  let q : KadQuery = {
    target: target.to_owned(),
    k,
    alpha,
    quorum,
    queried: [],
    candidates,
    values: [],
  }
  q.sort_candidates()
  q
}

///|
fn KadQuery::sort_candidates(self : KadQuery) -> Unit {
  let target = self.target
  self.candidates.sort_by(fn(a, b) {
    cmp_distance(
      xor_distance(a.bytes()[:], target[:])[:],
      xor_distance(b.bytes()[:], target[:])[:],
    )
  })
}

///|
/// Select up to `alpha` unqueried peers closest to `target` for the next round.
pub fn KadQuery::next_batch(self : KadQuery) -> Array[@id.PeerId] {
  self.sort_candidates()
  let batch : Array[@id.PeerId] = []
  for p in self.candidates {
    if !self.queried.contains(p) {
      batch.push(p)
      self.queried.push(p)
      if batch.length() >= self.alpha {
        break
      }
    }
  }
  batch
}

///|
/// Feed newly discovered peers and an optional value back from a queried node.
pub fn KadQuery::ingest(
  self : KadQuery,
  closer : Array[@id.PeerId],
  value? : Bytes?,
) -> Unit {
  for p in closer {
    if !self.candidates.contains(p) {
      self.candidates.push(p)
    }
  }
  match value {
    Some(Some(v)) => self.values.push(v)
    _ => ()
  }
  self.sort_candidates()
}

///|
/// Return true when quorum values are collected or no unqueried candidates remain.
pub fn KadQuery::is_done(self : KadQuery) -> Bool {
  if self.values.length() >= self.quorum {
    return true
  }
  for p in self.candidates {
    if !self.queried.contains(p) {
      return false
    }
  }
  true
}

///|
/// Return the `k` closest discovered peers to `target`.
pub fn KadQuery::result_peers(self : KadQuery) -> Array[@id.PeerId] {
  self.sort_candidates()
  let out : Array[@id.PeerId] = []
  for i = 0; i < self.candidates.length() && i < self.k; i = i + 1 {
    out.push(self.candidates[i])
  }
  out
}

///|
/// Partition seed peers into `d` disjoint round-robin lanes (S/Kademlia disjoint paths).
pub fn disjoint_seeds(
  initial : Array[@id.PeerId],
  paths : Int32,
) -> Array[Array[@id.PeerId]] {
  let n = if paths <= 0 { 1 } else { paths }
  let lanes : Array[Array[@id.PeerId]] = []
  for _i = 0; _i < n; _i = _i + 1 {
    lanes.push([])
  }
  for i = 0; i < initial.length(); i = i + 1 {
    lanes[i % n].push(initial[i])
  }
  lanes
}

///|
/// Select the majority value across disjoint-path lookup results to resist poisoning.
pub fn majority_value(values : Array[Bytes]) -> Bytes? {
  if values.length() == 0 {
    return None
  }
  let mut best = values[0]
  let mut best_count = 0
  for v in values {
    let mut cnt = 0
    for w in values {
      if w == v {
        cnt = cnt + 1
      }
    }
    if cnt > best_count {
      best_count = cnt
      best = v
    }
  }
  Some(best)
}
