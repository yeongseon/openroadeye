"""Label adapters for a SYNTHETIC schema.

No real dataset schema is encoded here: actual field names and meanings are
only mapped after the access decision in #35. Unrecognised values never become
a positive label.
"""

LANE_KINDS = {"synthetic_solid": "solid", "synthetic_dashed": "dashed"}
EVENT_LABELS = {"synthetic_crossing": "event"}


class SchemaError(ValueError):
    pass


def lane_kind(record):
    if not isinstance(record.get("line_type"), str):
        raise SchemaError("line_type must be a string")
    return LANE_KINDS.get(record["line_type"], "unknown")


def event_truth(record):
    """A dataset category is not assumed to mean a visible solid-line crossing."""
    try:
        category = record["category"]
        start, end = record["start_ns"], record["end_ns"]
        direction = record["direction"]
    except KeyError as missing:
        raise SchemaError(f"missing field {missing}") from None
    if (not all(type(v) is int and v >= 0 for v in (start, end)) or start > end
            or direction not in ("left_to_right", "right_to_left")):
        raise SchemaError("invalid event times or direction")
    return {"label": EVENT_LABELS.get(category, "uncertain"),
            "start_ns": start, "end_ns": end, "direction": direction}
