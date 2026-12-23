//! Headless CLI skeleton for Ten Thousand Daos v2.

use std::io::{BufRead, Write};

use clap::{Parser, Subcommand};
use sim_session::SimHost;

/// Command-line interface for headless simulation and export tasks.
#[derive(Debug, Parser)]
#[command(name = "sim-cli", version)]
struct Cli {
    #[command(subcommand)]
    command: Commands,
}

#[derive(Debug, Subcommand)]
enum Commands {
    /// Emits a JSON pong response from a fresh `SimHost`.
    Ping,
    /// Executes newline-delimited JSON requests (`WireRequest` or `{"kind":"step"}`)
    /// against a stateful `SimHost` and emits one JSON reply line per input line.
    Post {
        /// Optional decimal u64 world seed (defaults to `SimHost::default()` seed).
        #[arg(long)]
        seed: Option<u64>,
    },
}

fn main() {
    let cli = Cli::parse();
    let mut out = std::io::stdout().lock();
    match cli.command {
        Commands::Ping => {
            let mut host = SimHost::default();
            let reply = host.post(
                br#"{"kind":"command","command":{"kind":"ping","nonce":"cli"},"locale":"en"}"#,
            );
            let _ = out.write_all(&reply);
            let _ = out.write_all(b"\n");
        }
        Commands::Post { seed } => {
            let mut host = match seed {
                Some(s) => SimHost::new(s),
                None => SimHost::default(),
            };
            let stdin = std::io::stdin().lock();
            for line_res in stdin.lines() {
                let Ok(line) = line_res else {
                    break;
                };
                let trimmed = line.trim();
                if trimmed.is_empty() {
                    continue;
                }
                let reply = if trimmed == r#"{"kind":"step"}"# {
                    host.step()
                } else {
                    host.post(trimmed.as_bytes())
                };
                if out.write_all(&reply).is_err()
                    || out.write_all(b"\n").is_err()
                    || out.flush().is_err()
                {
                    break;
                }
            }
        }
    }
}
