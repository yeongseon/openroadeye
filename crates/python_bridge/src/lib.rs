use openroadeye_core::Session as CoreSession;
use pyo3::{exceptions::PyValueError, prelude::*};

fn err(e: impl std::fmt::Display) -> PyErr {
    PyValueError::new_err(e.to_string())
}

/// Replays JSON Lines text and returns the events as a JSON array.
#[pyfunction]
fn replay_json(jsonl: &str) -> PyResult<String> {
    let events = openroadeye_core::replay(jsonl).map_err(err)?;
    serde_json::to_string(&events).map_err(err)
}

/// One engine session. Errors returned by the Rust core for valid Python
/// `str` input are `ValueError` whose message is the contract code:
/// unsupported_version, invalid_observation, stale_frame, closed_session.
/// Argument conversion failures (non-`str`, lone surrogates) are raised by
/// PyO3 before the contract applies and carry no contract code.
#[pyclass]
struct Session {
    inner: CoreSession,
}

#[pymethods]
impl Session {
    #[new]
    fn new(header_json: &str) -> PyResult<Self> {
        Ok(Self {
            inner: CoreSession::start(header_json).map_err(err)?,
        })
    }

    /// Feeds one frame record (JSON) and returns the new events as a JSON array.
    /// A rejected frame leaves the session unchanged and can be retried.
    fn feed_json(&mut self, frame_json: &str) -> PyResult<String> {
        let events = self.inner.feed_line(frame_json).map_err(err)?;
        serde_json::to_string(&events).map_err(err)
    }

    /// Aggregate counters as a JSON object.
    fn stats_json(&self) -> PyResult<String> {
        serde_json::to_string(&self.inner.stats()).map_err(err)
    }

    /// Idempotent.
    fn stop(&mut self) {
        self.inner.stop();
    }

    /// Header `session_id`, or None when the header had none.
    #[getter]
    fn session_id(&self) -> Option<String> {
        self.inner.session_id().map(str::to_owned)
    }

    #[getter]
    fn closed(&self) -> bool {
        self.inner.is_closed()
    }
}

#[pymodule]
fn openroadeye(m: &Bound<'_, PyModule>) -> PyResult<()> {
    m.add_function(wrap_pyfunction!(replay_json, m)?)?;
    m.add_class::<Session>()
}
