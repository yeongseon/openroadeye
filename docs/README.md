# Design documentation

English is the canonical technical language; the Korean README explains the project to local users. The target design is proposed for implementation and evidence-gated. It does not change existing runtime behavior.

| Document | Responsibility |
| --- | --- |
| [PRODUCT.md](PRODUCT.md) | users, MVP, user flows and non-goals |
| [ARCHITECTURE.md](ARCHITECTURE.md) | runtime boundaries, migration, interfaces and failure handling |
| [CORE.md](CORE.md) | implemented core contract, replay format and its limits |
| [ADR.md](ADR.md) | architecture decisions and alternatives |
| [ML_DATA.md](ML_DATA.md) | candidate models, data provenance, training and export |
| [VALIDATION_PLAN.md](VALIDATION_PLAN.md) | acceptance gates and benchmark protocol |
| [DATA_ACCESS.md](DATA_ACCESS.md) | dated AI-Hub eligibility and allowed-use decision |
| [RIGHTS.md](RIGHTS.md) | component and artifact rights inventory |
| [PRIVACY.md](PRIVACY.md) | threat model, privacy and safe use |
| [ROADMAP.md](ROADMAP.md) | issue dependencies, release and project operations |
| [RESEARCH.md](RESEARCH.md) | upstream references and related work to assess |
| [Historical validation](../VALIDATION.md) | actual prior results; not a target specification |
| [Contributor guide](../CONTRIBUTING.md) / [Agent guide](../AGENTS.md) | development and contribution policy |

When changing a contract, update the corresponding design, fixtures, tests and issue in the same PR. New results must appear in validation records with a dated evidence link. Do not convert targets into measured values.
