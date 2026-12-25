name = "moonbitstack/moonp2p"

version = "0.2.2"

readme = "README.md"

repository = "https://github.com/moonbitstack/moonp2p"

license = "Apache-2.0"

keywords = [
  "p2p",
  "libp2p",
  "multiaddr",
  "yamux",
  "noise",
  "kademlia",
  "gossipsub",
  "rust-libp2p",
  "go-libp2p",
  "js-libp2p",
]

description = "libp2p networking stack: PeerId/Multiaddr, Yamux/Noise XX mux, Swarm CRDT peer-state sync, Kademlia DHT and GossipSub v1.1."

source = "src"

import {
  "moonbitstack/moonbase@0.7.0",
  "moonbitstack/mooncrypt@0.7.1",
  "moonbitstack/moonip@0.3.0",
  "moonbitstack/moonvar@0.4.0",
  "moonbitstack/moonnet@0.5.1",
  "moonbitstack/moontls@0.11.1",
  "moonbitstack/moonquic@0.5.1",
  "moonbitstack/moonrtc@0.2.2",
  "moonbitstack/moondns@0.2.1",
  "moonbitstack/mooncrdt@0.2.2",
}
