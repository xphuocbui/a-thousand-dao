//! Architectural DAG purity checks enforced via `cargo metadata`.

use std::collections::{BTreeMap, BTreeSet};
use std::process::Command;

use serde_json::Value;

fn workspace_dep_graph() -> BTreeMap<String, BTreeSet<String>> {
    let manifest_dir = env!("CARGO_MANIFEST_DIR");
    let output = Command::new("cargo")
        .args(["metadata", "--no-deps", "--format-version", "1"])
        .current_dir(manifest_dir)
        .output()
        .expect("cargo metadata failed to run");
    assert!(
        output.status.success(),
        "cargo metadata exited non-zero: {}",
        String::from_utf8_lossy(&output.stderr)
    );
    let meta: Value = serde_json::from_slice(&output.stdout).expect("invalid cargo metadata JSON");
    let packages = meta["packages"]
        .as_array()
        .expect("cargo metadata missing packages array");

    let mut graph = BTreeMap::new();
    for pkg in packages {
        let name = pkg["name"]
            .as_str()
            .expect("package missing name")
            .to_owned();
        let mut deps = BTreeSet::new();
        if let Some(dep_list) = pkg["dependencies"].as_array() {
            for dep in dep_list {
                let kind = dep["kind"].as_str().unwrap_or("normal");
                if kind == "dev" {
                    continue;
                }
                if let Some(dep_name) = dep["name"].as_str() {
                    deps.insert(dep_name.to_owned());
                }
            }
        }
        graph.insert(name, deps);
    }
    graph
}

fn transitive_deps(graph: &BTreeMap<String, BTreeSet<String>>, root: &str) -> BTreeSet<String> {
    let mut visited = BTreeSet::new();
    let mut stack = vec![root.to_owned()];
    while let Some(cur) = stack.pop() {
        let Some(next) = graph.get(&cur) else {
            continue;
        };
        for dep in next {
            if visited.insert(dep.clone()) {
                stack.push(dep.clone());
            }
        }
    }
    visited
}

#[test]
fn workspace_contains_all_14_crates_and_enforces_dag_purity() {
    let graph = workspace_dep_graph();
    assert_eq!(
        graph.len(),
        14,
        "expected exactly 14 workspace members, got {graph:?}"
    );

    for pure in ["sim-rules", "sim-combat"] {
        let deps = transitive_deps(&graph, pure);
        assert!(
            !deps.contains("sim-state"),
            "{pure} must never depend on sim-state (got {deps:?})"
        );
        assert!(
            !deps.contains("sim-world")
                && !deps.contains("sim-story")
                && !deps.contains("sim-session"),
            "{pure} must stay pure (got {deps:?})"
        );
    }

    for below_session in [
        "sim-core",
        "sim-data",
        "sim-rules",
        "sim-combat",
        "sim-state",
        "sim-world",
        "sim-story",
    ] {
        let deps = transitive_deps(&graph, below_session);
        assert!(
            !deps.contains("sim-api"),
            "{below_session} must not depend on sim-api (got {deps:?})"
        );
    }

    let steam_deps = transitive_deps(&graph, "napi-steam");
    let forbidden_steam: Vec<_> = steam_deps
        .iter()
        .filter(|d| d.starts_with("sim-"))
        .cloned()
        .collect();
    assert!(
        forbidden_steam.is_empty(),
        "napi-steam must have ZERO sim-* deps, found {forbidden_steam:?}"
    );
}
