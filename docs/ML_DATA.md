# ML and Korean data plan

No AI-Hub dataset has been acquired or used to train the current project. No selected new model has been implemented. The legacy detector is an upstream EfficientDet-Lite0 INT8 model downloaded at build time and checksum-verified. The legacy lane rule and ML Kit OCR are experimental baselines.

## Data catalog and rights gate
| Candidate | Potential role | Audit before use |
| --- | --- | --- |
| [AI-Hub 197](https://aihub.or.kr/aihubdata/data/view.do?dataSetSn=197) | road/lane marking labels | exact official title/version, line type, visibility and coordinate labels |
| [AI-Hub 71555](https://aihub.or.kr/aihubdata/data/view.do?dataSetSn=71555) | traffic-event videos | label categories from citizen report footage; lane crossing mapping, temporality, negative clips, approval constraints |
| [AI-Hub 628](https://aihub.or.kr/aihubdata/data/view.do?dataSetSn=628) | lane-use context | label schema, actual fit and source domain |
| [AI-Hub 172](https://aihub.or.kr/aihubdata/data/view.do?dataSetSn=172) | plate OCR research | authorized use, readability, ground-truth provenance and CCTV-to-phone domain mismatch |

Review [AI-Hub usage policy](https://aihub.or.kr/intrcn/guid/usagepolicy.do) and [FAQ](https://aihub.or.kr/aihubnews/faq/list.do), consulted 2026-12-22. The policy distinguishes authorized use, foreign users/transfers and raw-data disclosure. FAQ describes derivative-work use subject to conditions and attribution. Do not assume those general descriptions resolve every dataset-specific restriction, evaluation use, international use or model distribution. #6/#12 must document allowed activities, applicant eligibility, processing jurisdictions, source/derived artifact rights, attribution and review date before acquisition, evaluation, training or export. Obtain clarification if terms conflict or are unclear. No raw data, merely modified original data, real plates or recognizable clips in Git or third-party hosted CI. Public reproducibility must not require a private dataset.

## Data engineering
Track a versioned manifest: source ID/version/official name, upstream URL, license/terms reference, access status, approved processing conditions, data hash inventory, label schema, quality flags and anonymized aggregate counts; no private paths or identities. Use an offline local adapter, not a downloader that bypasses access rules. Split by trip/video/source and deduplicate correlated clips; no near-identical frames across train/validation/test. Keep negative/ambiguous cases, curves, junctions, shadows, rain, night, occlusion, camera shifts and ordinary driving. Strictly segregate calibration and test. Synthetic scenes are generated independently and clearly labelled. Share synthetic fixtures and aggregate metrics only. No staged unsafe/unlawful behavior.

## Candidate experiments
| Task | baseline | comparison |
| --- | --- | --- |
| Vehicles | EfficientDet-Lite0 INT8 (MediaPipe CPU) | licensed compact SSD/EfficientDet or similarly small detector; measure recall by object size |
| Markings | brightness/continuity heuristic | small segmentation or polyline network with solid/dashed/unknown labels |
| association | one IoU target | lightweight multi-object association in Rust; reject ambiguous track switches |
| ego motion | camera-only | paired camera/IMU compensation; ablate and measure on same sessions |
| OCR | bundled ML Kit Korean diagnostic | crop detection/quality gate, multi-read agreement vs single frame; optional, reject ambiguous, compare native alternative |

No large general-purpose LLM/VLM in the primary pipeline. Model selection requires evidence of accuracy, throughput, heat, model size and rights; do not train all candidates speculatively.

## Python and export
Use uv with pyproject.toml and uv.lock, pinned training framework versions, fixed random seeds and recorded config/hash. Prefer a single training/eval environment initially; compare PyTorch or other export-compatible framework before choosing. Keep sensitive local files and checkpoints outside Git; only synthetic fixtures in public tests. Proposed CLI: evaluate baseline/candidate on grouped holdout, report aggregate metrics; use PyO3/maturin to execute shared Rust replay (no independent Python reimplementation of event decisions). Export FP32 reference and candidate INT8/FP16 where runtime supports; calibrate only on training subsets; validate model IO shape/color/normalization, output semantics and tolerance, end-to-end event regression, CPU/GPU delegate availability and fallback. Native runtime selection: candidate LiteRT / MediaPipe, Core ML on iOS if suitable. Document exact runtime/platform requirements; no guaranteed accelerators.

## Model card and artifact policy
Each approved artifact requires model name/version/hash, input/output contract, weights origin, code/data/model license and attribution, training config and split hashes, test domain/metrics (including failures), device/latency, intended use and non-use. Distinguish model weights, source code, data, test fixtures and APK/IPA rights. Release only after explicit review #6/#8. No dataset, model or APK upload as part of this design PR.
