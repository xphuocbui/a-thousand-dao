//! Locked oracle, DAG purity, and Spike S4 verification suite.

#![forbid(unsafe_code)]

/// Marker confirming test crate compiles against `sim-session`.
#[must_use]
pub fn suite_ready() -> bool {
    sim_session::stack_ready()
}
