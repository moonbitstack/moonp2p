name = "moonbitstack/moonp2p"

version = "0.1.1"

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
  "moonbit",
]

description = "libp2p networking stack: PeerId/Multiaddr, Yamux/Noise XX mux, Swarm CRDT peer-state sync, Kademlia DHT and GossipSub v1.1."

source = "src"

import {
  "moonbitstack/moonbase@0.5.3",
  "moonbitstack/mooncrypt@0.5.4",
  "moonbitstack/moonip@0.2.2",
  "moonbitstack/moonvar@0.3.4",
  "moonbitstack/moonnet@0.4.2",
  "moonbitstack/moontls@0.10.8",
  "moonbitstack/moonquic@0.4.3",
  "moonbitstack/moonrtc@0.1.1",
  "moonbitstack/moondns@0.1.1",
  "moonbitstack/mooncrdt@0.1.0",
}
