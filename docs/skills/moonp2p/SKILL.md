---
name: moonp2p
description: libp2p PeerId, Multiaddr, Yamux/Noise XX, Swarm CRDT sync, Kademlia DHT and GossipSub v1.1 in MoonBit.
---

# moonp2p

Use `@moonp2p` for peer identity, multiaddr encoding, encrypted muxing, DHT routing, and GossipSub pubsub.

```moonbit
test "skill_kad_gossip" {
  let seed : Bytes = b"\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0a\x0b\x0c\x0d\x0e\x0f\x10\x11\x12\x13\x14\x15\x16\x17\x18\x19\x1a\x1b\x1c\x1d\x1e\x1f\x20"
  let pid = @moonp2p.keypair_from_seed(seed[:]).peer_id()
  let gs = @moonp2p.gossipsub(pid)
  gs.subscribe("events")
  let (msg, _) = gs.publish("events", 1UL, b"hi")
  assert_false(gs.receive(msg))
}
```
