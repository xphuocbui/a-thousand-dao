//! Synchronous bytes-in/bytes-out [`SimHost`] shared by WASM, N-API, and CLI.

use sim_api::{AudioCue, Command, FrontendBlock, Reply, U64Str, ViewReq, WireError, WireRequest};
use sim_core::GodotPcg32;

use crate::save::{SaveMeta, SavePayload, encode_ttd2};

/// Protocol version echoed in [`Reply::Pong`].
pub const WIRE_PROTOCOL_VERSION: &str = "v2-spike-s4";

/// Synchronous simulation host with zero threads and zero filesystem access.
#[derive(Debug, Clone)]
pub struct SimHost {
    seed: u64,
    season: u32,
    rng: GodotPcg32,
    frontend: FrontendBlock,
}

impl Default for SimHost {
    fn default() -> Self {
        Self::new(20_261_223)
    }
}

impl SimHost {
    /// Creates a new deterministic host initialized from `seed`.
    #[must_use]
    pub fn new(seed: u64) -> Self {
        Self {
            seed,
            season: 1,
            rng: GodotPcg32::from_seed(seed),
            frontend: FrontendBlock::default(),
        }
    }

    /// Processes one UTF-8 JSON [`WireRequest`] and returns UTF-8 JSON [`Reply`].
    pub fn post(&mut self, bytes: &[u8]) -> Vec<u8> {
        let reply = match serde_json::from_slice::<WireRequest>(bytes) {
            Ok(WireRequest::Command { command, .. }) => self.handle_command(command),
            Ok(WireRequest::View { view, .. }) => self.handle_view(view),
            Err(err) => Reply::Error {
                error: WireError {
                    code: "bad_request".to_owned(),
                    message: err.to_string(),
                },
            },
        };
        serialize_reply(&reply)
    }

    /// Advances the simulation by one season and returns the summary reply.
    pub fn step(&mut self) -> Vec<u8> {
        let reply = self.advance_one_season(false);
        serialize_reply(&reply)
    }

    /// Deterministic 64-bit state digest used for native/WASM parity checks.
    #[must_use]
    pub fn state_hash(&self) -> u64 {
        let mut h: u64 = 0xcbf2_9ce4_8422_2325;
        for byte in self
            .seed
            .to_le_bytes()
            .into_iter()
            .chain(self.season.to_le_bytes())
            .chain(self.rng.state().to_le_bytes())
            .chain(self.frontend.observer_map_lens.bytes())
        {
            h ^= u64::from(byte);
            h = h.wrapping_mul(0x0100_0000_01b3);
        }
        h
    }

    /// Builds a [`SavePayload`] snapshot from current state.
    #[must_use]
    pub fn save_payload(&self) -> SavePayload {
        SavePayload {
            season: self.season,
            seed: self.seed.to_string(),
            rng_state: self.rng.state().to_string(),
            def_strings: Vec::new(),
            frontend: self.frontend.clone(),
        }
    }

    fn handle_command(&mut self, command: Command) -> Reply {
        match command {
            Command::Ping { nonce } => Reply::Pong {
                protocol: WIRE_PROTOCOL_VERSION.to_owned(),
                nonce,
                state_hash: U64Str::from_u64(self.state_hash()),
            },
            Command::PassSeason { observer_only } => self.advance_one_season(observer_only),
            Command::SetFrontendBlock { frontend } => {
                self.frontend = frontend;
                Reply::FrontendState {
                    frontend: self.frontend.clone(),
                }
            }
            Command::SaveSnapshot => {
                let meta = SaveMeta {
                    schema_version: 1,
                    season: self.season,
                    seed: self.seed.to_string(),
                    label: format!("Season {}", self.season),
                };
                let payload = self.save_payload();
                match encode_ttd2(&meta, &payload) {
                    Ok(archive) => {
                        let raw_len = if archive.len() >= 14 {
                            u32::from_le_bytes([archive[10], archive[11], archive[12], archive[13]])
                        } else {
                            0
                        };
                        Reply::SaveSnapshot {
                            ttd2_base64: encode_base64(&archive),
                            raw_len,
                        }
                    }
                    Err(err) => Reply::Error {
                        error: WireError {
                            code: "save_failed".to_owned(),
                            message: err.to_string(),
                        },
                    },
                }
            }
        }
    }

    fn handle_view(&self, view: ViewReq) -> Reply {
        match view {
            ViewReq::HudSummary => Reply::HudSummary {
                season: self.season,
                seed: U64Str::from_u64(self.seed),
                rng_state: U64Str::from_u64(self.rng.state()),
                state_hash: U64Str::from_u64(self.state_hash()),
                audio_cues: Vec::new(),
            },
            ViewReq::FrontendState => Reply::FrontendState {
                frontend: self.frontend.clone(),
            },
        }
    }

    fn advance_one_season(&mut self, _observer_only: bool) -> Reply {
        self.season = self.season.saturating_add(1);
        let _ = self.rng.next_u32();
        Reply::HudSummary {
            season: self.season,
            seed: U64Str::from_u64(self.seed),
            rng_state: U64Str::from_u64(self.rng.state()),
            state_hash: U64Str::from_u64(self.state_hash()),
            audio_cues: vec![AudioCue::SeasonAdvance {
                season: self.season,
            }],
        }
    }
}

fn serialize_reply(reply: &Reply) -> Vec<u8> {
    serde_json::to_vec(reply).unwrap_or_else(|_| {
        br#"{"kind":"sim_fault","reason":"reply serialization failed"}"#.to_vec()
    })
}

fn encode_base64(input: &[u8]) -> String {
    const TABLE: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let mut out = String::with_capacity(input.len().div_ceil(3) * 4);
    for chunk in input.chunks(3) {
        let b0 = u32::from(chunk[0]);
        let b1 = if chunk.len() > 1 {
            u32::from(chunk[1])
        } else {
            0
        };
        let b2 = if chunk.len() > 2 {
            u32::from(chunk[2])
        } else {
            0
        };
        let n = (b0 << 16) | (b1 << 8) | b2;
        out.push(TABLE[((n >> 18) & 0x3f) as usize] as char);
        out.push(TABLE[((n >> 12) & 0x3f) as usize] as char);
        if chunk.len() > 1 {
            out.push(TABLE[((n >> 6) & 0x3f) as usize] as char);
        } else {
            out.push('=');
        }
        if chunk.len() > 2 {
            out.push(TABLE[(n & 0x3f) as usize] as char);
        } else {
            out.push('=');
        }
    }
    out
}
