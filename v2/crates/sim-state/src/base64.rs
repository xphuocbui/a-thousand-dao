//! Strict base64 decoder for packed Godot save fields (`tree_nodes`).

use sim_core::{SimError, SimResult};

/// Decodes standard padded base64, ignoring whitespace; any truncated or misplaced
/// padding is a corrupt save rather than silently shorter data.
pub fn decode_base64(input: &str) -> SimResult<Vec<u8>> {
    let mut out = Vec::with_capacity((input.len() / 4) * 3);
    let mut buf = [0u8; 4];
    let mut len = 0usize;
    let mut pad = 0usize;
    let mut done = false;
    for b in input.bytes() {
        if b.is_ascii_whitespace() {
            continue;
        }
        if done || (pad > 0 && b != b'=') {
            return Err(corrupt("data after base64 padding"));
        }
        let val = match b {
            b'A'..=b'Z' => b - b'A',
            b'a'..=b'z' => b - b'a' + 26,
            b'0'..=b'9' => b - b'0' + 52,
            b'+' => 62,
            b'/' => 63,
            b'=' => {
                pad += 1;
                0
            }
            _ => {
                return Err(corrupt(&format!("invalid base64 byte {b}")));
            }
        };
        buf[len] = val;
        len += 1;
        if len == 4 {
            if pad > 2 {
                return Err(corrupt("bad base64 padding"));
            }
            if (pad == 2 && (buf[1] & 0x0f) != 0) || (pad == 1 && (buf[2] & 0x03) != 0) {
                return Err(corrupt("non-zero base64 padding bits"));
            }
            let n = (u32::from(buf[0]) << 18)
                | (u32::from(buf[1]) << 12)
                | (u32::from(buf[2]) << 6)
                | u32::from(buf[3]);
            out.push(((n >> 16) & 0xff) as u8);
            if pad < 2 {
                out.push(((n >> 8) & 0xff) as u8);
            }
            if pad < 1 {
                out.push((n & 0xff) as u8);
            }
            len = 0;
            done = pad > 0;
            pad = 0;
        }
    }
    if len != 0 {
        return Err(corrupt("truncated base64"));
    }
    Ok(out)
}

fn corrupt(reason: &str) -> SimError {
    SimError::SaveCorrupt {
        reason: format!("invalid base64: {reason}"),
    }
}

#[cfg(test)]
mod tests {
    use super::decode_base64;

    #[test]
    fn decodes_padded_input_and_rejects_damage() {
        assert_eq!(decode_base64("AQIDBA==").unwrap(), [1, 2, 3, 4]);
        assert_eq!(decode_base64("AQID").unwrap(), [1, 2, 3]);
        assert_eq!(decode_base64("").unwrap(), Vec::<u8>::new());
        for bad in ["AQIDB", "AQIDBA=", "A===", "AQ==AQ==", "A=ID", "AQ*D"] {
            assert!(decode_base64(bad).is_err(), "{bad} must be rejected");
        }
    }
}
