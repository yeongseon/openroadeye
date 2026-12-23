# AI-Hub dataset qualification

Checked 2026-12-23 for #35 from public pages only (some were stored copies a few days old). No application, login, download or sample inspection was done. This is not legal advice.

**Current decision: every activity on actual data is blocked.** Synthetic work may continue.

## Candidates
All four pages state that only Korean nationals may apply and that downloads need approval.

| ID | Official name | Version | Relevant labels | Fit |
| --- | --- | --- | --- | --- |
| [197](https://aihub.or.kr/aihubdata/data/view.do?dataSetSn=197) | 차선/횡단보도 인지 영상(수도권) | 1.1 (2021-11) | lane polylines with colour and solid/dotted type; stop lines; crosswalks | best fit for marking type |
| [71555](https://aihub.or.kr/aihubdata/data/view.do?dataSetSn=71555) | 교통법규 위반 상황 데이터 | 1.1 (2023-12) | signal, helmet, centre-line and lane-change violations; boxes, polygons, polylines | event candidates; categories are not assumed equal to our visual event |
| [628](https://aihub.or.kr/aihubdata/data/view.do?dataSetSn=628) | 차로 위반 영상 데이터 | 1.1 (2022-11) | lane, vehicle, violation status (segmentation) | possible; source video 5 fps |
| [172](https://aihub.or.kr/aihubdata/data/view.do?dataSetSn=172) | 자동차 차종/연식/번호판 인식용 영상 | 1.3 (2026-10) | vehicle attributes and plate text | OCR only; crops, plate handling in the full set not described |

## Activities
From the [usage policy](https://aihub.or.kr/intrcn/guid/usagepolicy.do). Per-dataset terms shown at application time may be stricter and have not been seen.

| Activity | Status | Reason |
| --- | --- | --- |
| Apply and download | unknown | depends on the applicant's eligibility and stated purpose |
| Train a model | unknown | general policy allows use for AI training after agreement; no approval exists |
| Evaluate only | unknown | the general wording names training; ask whether evaluation alone is covered |
| Process or transfer outside Korea, including hosted CI | blocked | needs a separate agreement with the performing institutions and NIA |
| Share raw or modified data | blocked | needs approval |
| Publish derived weights | unknown | the policy page does not address trained models |
| Commercial use | unknown | R&D is allowed; sale or other commercial use needs separate consultation |

Attribution to the NIA project is required, including for derivative works. Personal information found in data must be reported and deleted, and re-identification is prohibited.

## Questions for the owner, then the provider
1. Is the applicant a Korean national applying for a stated, permitted purpose?
2. Does that purpose cover evaluation as well as training?
3. May trained weights be published in an open-source app, including to users outside Korea?
4. May aggregate metrics be published?
