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

///|
/// Kademlia XOR ultrametric strong triangle inequality on bit positions:
/// for leading-zero bucket levels, `d(a, c) <= max(d(a, b), d(b, c))`.
pub fn law_kad_xor_strong_triangle(
  dab : Int32,
  dbc : Int32,
  dac : Int32,
) -> Bool where {
  proof_require: dab >= 0 &&
  dbc >= 0 &&
  dac >= 0 &&
  dab <= 255 &&
  dbc <= 255 &&
  (dac == dab || dac == dbc || (dab == dbc && dac <= dab)),
  proof_ensure: res => res,
} {
  let m = if dab >= dbc { dab } else { dbc }
  dac <= m
}

///|
/// GossipSub v1.1 outbound quota satisfies `0 <= D_out < D_low <= D`.
pub fn law_gossip_outbound_quota(
  d_out : Int32,
  d_low : Int32,
  d : Int32,
) -> Bool where {
  proof_require: d_out >= 0 && d_out < d_low && d_low <= d,
  proof_ensure: res => res,
} {
  d_out >= 0 && d_out < d_low && d_low <= d
}

///|
/// Circuit Relay v2 byte and duration quota deduction preserves non-negativity.
pub fn law_relay_quota_nonneg(
  limit_bytes : Int32,
  used_bytes : Int32,
  send_bytes : Int32,
  limit_ms : Int32,
  elapsed_ms : Int32,
) -> Bool where {
  proof_require: limit_bytes >= 0 &&
  used_bytes >= 0 &&
  send_bytes >= 0 &&
  used_bytes <= limit_bytes &&
  send_bytes <= limit_bytes - used_bytes &&
  limit_ms >= 0 &&
  elapsed_ms >= 0 &&
  elapsed_ms <= limit_ms,
  proof_ensure: res => res,
} {
  let rem_bytes = limit_bytes - used_bytes - send_bytes
  let rem_ms = limit_ms - elapsed_ms
  rem_bytes >= 0 && rem_ms >= 0
}

///|
/// Yamux flow-control window send and credit update never underflow or overflow.
pub fn law_yamux_window_safe(
  win : Int32,
  send_len : Int32,
  grant : Int32,
  max_win : Int32,
) -> Bool where {
  proof_require: max_win > 0 &&
  win >= 0 &&
  win <= max_win &&
  send_len >= 0 &&
  send_len <= win &&
  grant >= 0 &&
  grant <= max_win - (win - send_len),
  proof_ensure: res => res,
} {
  let next = win - send_len + grant
  next >= 0 && next <= max_win
}
