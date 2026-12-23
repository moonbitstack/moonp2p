///|
test "moonp2p formal laws" {
  assert_true(@laws.law_peer_multihash_len(32))
  assert_true(@laws.law_metric_symmetric(10, 40))
  assert_true(@laws.law_kad_bucket_bounds(128))
  assert_true(@laws.law_yamux_header_len(12))
  assert_true(@laws.law_gossip_mesh_bounds(4, 6, 12))
}
