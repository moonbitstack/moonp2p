///|
test "moonp2p formal laws" {
  assert_true(@laws.law_peer_multihash_len(32))
  assert_true(@laws.law_metric_symmetric(10, 40))
  assert_true(@laws.law_kad_bucket_bounds(128))
  assert_true(@laws.law_yamux_header_len(12))
  assert_true(@laws.law_gossip_mesh_bounds(4, 6, 12))
  assert_true(@laws.law_kad_xor_strong_triangle(10, 20, 20))
  assert_true(@laws.law_gossip_outbound_quota(2, 4, 6))
  assert_true(@laws.law_relay_quota_nonneg(131072, 1000, 2000, 120000, 5000))
  assert_true(@laws.law_yamux_window_safe(262144, 4096, 4096, 262144))
}
