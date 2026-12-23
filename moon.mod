name = "moonbitstack/moonp2p"

version = "0.2.0"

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
  "moonbitstack/moonbase@0.6.0",
  "moonbitstack/mooncrypt@0.5.5",
  "moonbitstack/moonip@0.2.3",
  "moonbitstack/moonvar@0.3.5",
  "moonbitstack/moonnet@0.4.3",
  "moonbitstack/moontls@0.10.9",
  "moonbitstack/moonquic@0.4.4",
  "moonbitstack/moonrtc@0.1.3",
  "moonbitstack/moondns@0.1.3",
  "moonbitstack/mooncrdt@0.1.2",
}
