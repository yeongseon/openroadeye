/// Synthetic replay used by the explicit "Replay" action. Byte-identical to
/// `fixtures/replay/solid_crossing.jsonl` (checked by the integration test).
/// No camera or road data is involved.
const String syntheticSolidCrossingJsonl = r'''{"contract_version":1}
{"frame_seq":0,"capture_ns":0,"vehicles":[{"bbox":[0.28,0.5,0.48,0.8],"confidence":0.9}],"lanes":[{"points":[[0.5,0.4],[0.5,1.0]],"kind":"solid","confidence":0.9}]}
{"frame_seq":1,"capture_ns":100000000,"vehicles":[{"bbox":[0.28,0.5,0.48,0.8],"confidence":0.9}],"lanes":[{"points":[[0.5,0.4],[0.5,1.0]],"kind":"solid","confidence":0.9}]}
{"frame_seq":2,"capture_ns":200000000,"vehicles":[{"bbox":[0.28,0.5,0.48,0.8],"confidence":0.9}],"lanes":[{"points":[[0.5,0.4],[0.5,1.0]],"kind":"solid","confidence":0.9}]}
{"frame_seq":3,"capture_ns":300000000,"vehicles":[{"bbox":[0.34,0.5,0.54,0.8],"confidence":0.9}],"lanes":[{"points":[[0.5,0.4],[0.5,1.0]],"kind":"solid","confidence":0.9}]}
{"frame_seq":4,"capture_ns":400000000,"vehicles":[{"bbox":[0.4,0.5,0.6,0.8],"confidence":0.9}],"lanes":[{"points":[[0.5,0.4],[0.5,1.0]],"kind":"solid","confidence":0.9}]}
{"frame_seq":5,"capture_ns":500000000,"vehicles":[{"bbox":[0.46,0.5,0.66,0.8],"confidence":0.9}],"lanes":[{"points":[[0.5,0.4],[0.5,1.0]],"kind":"solid","confidence":0.9}]}
{"frame_seq":6,"capture_ns":600000000,"vehicles":[{"bbox":[0.52,0.5,0.72,0.8],"confidence":0.9}],"lanes":[{"points":[[0.5,0.4],[0.5,1.0]],"kind":"solid","confidence":0.9}]}
{"frame_seq":7,"capture_ns":700000000,"vehicles":[{"bbox":[0.52,0.5,0.72,0.8],"confidence":0.9}],"lanes":[{"points":[[0.5,0.4],[0.5,1.0]],"kind":"solid","confidence":0.9}]}
{"frame_seq":8,"capture_ns":800000000,"vehicles":[{"bbox":[0.52,0.5,0.72,0.8],"confidence":0.9}],"lanes":[{"points":[[0.5,0.4],[0.5,1.0]],"kind":"solid","confidence":0.9}]}
''';
