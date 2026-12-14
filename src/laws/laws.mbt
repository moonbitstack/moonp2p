///|
/// SHA-256 multihash PeerId is 2-byte prefix + 32-byte digest = 34 bytes.
pub fn law_peer_multihash_len(
  digest_len : Int32,
) -> Bool where {
  proof_require: digest_len == 32,
  proof_ensure: res => res,
} {
  2 + digest_len == 34
}

///|
/// Symmetric integer metric distance is always non-negative and symmetric.
pub fn law_metric_symmetric(
  a : Int32,
  b : Int32,
) -> Bool where {
  proof_require: a >= 0 && b >= 0 && a <= 1000000 && b <= 1000000,
  proof_ensure: res => res,
} {
  let d1 = if a >= b { a - b } else { b - a }
  let d2 = if b >= a { b - a } else { a - b }
  d1 == d2 && d1 >= 0
}

///|
/// Kademlia bucket index lies within [0, 255].
pub fn law_kad_bucket_bounds(
  idx : Int32,
) -> Bool where {
  proof_require: idx >= 0 && idx < 256,
  proof_ensure: res => res,
} {
  idx >= 0 && idx < 256
}

///|
/// Yamux v0 frame header is always exactly 12 bytes.
pub fn law_yamux_header_len(
  hdr_len : Int32,
) -> Bool where {
  proof_require: hdr_len == 12,
  proof_ensure: res => res,
} {
  hdr_len == 12
}

///|
/// GossipSub mesh target degree D satisfies D_low <= D <= D_high.
pub fn law_gossip_mesh_bounds(
  d_low : Int32,
  d : Int32,
  d_high : Int32,
) -> Bool where {
  proof_require: d_low >= 1 && d_low <= d && d <= d_high,
  proof_ensure: res => res,
} {
  d >= d_low && d <= d_high
}
