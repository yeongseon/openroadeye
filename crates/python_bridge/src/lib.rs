use pyo3::{exceptions::PyValueError, prelude::*};

/// Replays JSON Lines text and returns the events as a JSON array.
#[pyfunction]
fn replay_json(jsonl: &str) -> PyResult<String> {
    let events =
        openroadeye_core::replay(jsonl).map_err(|e| PyValueError::new_err(e.to_string()))?;
    serde_json::to_string(&events).map_err(|e| PyValueError::new_err(e.to_string()))
}

#[pymodule]
fn openroadeye(m: &Bound<'_, PyModule>) -> PyResult<()> {
    m.add_function(wrap_pyfunction!(replay_json, m)?)
}
