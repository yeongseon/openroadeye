"""Event and OCR metric math. Pure functions; no files, footage or identifiers."""

import math

Z95 = 1.959963984540054


def wilson(successes, total):
    """95% Wilson interval, or None when there is nothing to measure."""
    if total == 0:
        return None
    p = successes / total
    denom = 1 + Z95**2 / total
    centre = (p + Z95**2 / (2 * total)) / denom
    half = Z95 * math.sqrt(p * (1 - p) / total + Z95**2 / (4 * total**2)) / denom
    return [max(0.0, centre - half), min(1.0, centre + half)]


def ratio(successes, total):
    return {"count": successes, "total": total,
            "value": successes / total if total else None,
            "ci95": wilson(successes, total)}


def _overlaps(event, truth, tolerance_ns):
    return (event["start_ns"] <= truth["end_ns"] + tolerance_ns
            and event["end_ns"] >= truth["start_ns"] - tolerance_ns)


def _assign(predicted, truths, tolerance_ns):
    """Maximum one-to-one matching; returns {prediction index: truth index}."""
    owner = {}

    def place(p, seen):
        for t, truth in enumerate(truths):
            if (t in seen or predicted[p]["direction"] != truth["direction"]
                    or not _overlaps(predicted[p], truth, tolerance_ns)):
                continue
            seen.add(t)
            if t not in owner or place(owner[t], seen):
                owner[t] = p
                return True
        return False

    for p in range(len(predicted)):
        place(p, set())
    return {p: t for t, p in owner.items()}


def match_clip(predicted, truth, tolerance_ns):
    """Counts for one clip.

    Truth labelled "uncertain" is left out of both precision and recall: an
    otherwise unmatched prediction inside it is reported as ignored.
    """
    events = [t for t in truth if t["label"] == "event"]
    unsure = [t for t in truth if t["label"] == "uncertain"]
    matched = _assign(predicted, events, tolerance_ns)
    counts = dict(true_positive=len(matched), missed=len(events) - len(matched),
                  false_positive=0, duplicate=0, wrong_direction=0, ignored_uncertain=0)
    for p, event in enumerate(predicted):
        if p in matched:
            continue
        near = [t for t in events if _overlaps(event, t, tolerance_ns)]
        if any(t["direction"] == event["direction"] for t in near):
            counts["duplicate"] += 1
        elif any(_overlaps(event, t, tolerance_ns) for t in unsure):
            counts["ignored_uncertain"] += 1
            continue
        elif near:
            counts["wrong_direction"] += 1
        counts["false_positive"] += 1
    return counts


def ocr_report(cases):
    """Coverage and full-string accuracy. Strings are compared, never returned."""
    readable = [c for c in cases if c["readable"]]
    reads = [c for c in cases if c["read"] is not None]

    def exact(c):
        return c["readable"] and c["read"] == c["truth"]

    return {
        "cases": len(cases),
        "coverage": ratio(len(reads), len(cases)),
        "rejected": len(cases) - len(reads),
        "exact_on_readable": ratio(sum(map(exact, readable)), len(readable)),
        "exact_on_all": ratio(sum(map(exact, cases)), len(cases)),
        "wrong_reads": sum(not exact(c) for c in reads),
    }
