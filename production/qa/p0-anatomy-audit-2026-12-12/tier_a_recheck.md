# Tier-A `p0` Cast Anatomy Re-Check Report

- **Date:** 2026-12-12
- **Scope:** All 24 contact sheets (`p0_sheet_001.jpg` through `p0_sheet_024.jpg`, 216 portraits `#0001`–`#0216` covering all 209 Tier-A cast)
- **Method:** Visual inspection in batches of 4 sheets per turn, checking thumb-side handedness, finger/toe counts, extra/phantom limbs or hands, bent shafts, phasing weapons/flutes, and facial glitches, followed by full-resolution `.webp` zoom-in verification on all suspects in `assets/portraits/cast/<key>.webp`.

## Flagged Defects

| # | Key | Severity | Exact Defect |
|---|---|---|---|
| #0062 | `ham_tan_chung` | CRITICAL | Disembodied 3rd phantom hand (4 pale fingers) gripping the lantern pole behind his left shoulder while his left hand holds the bell at his chest and his right sleeve hangs down at his side (viewer's left). |
| #0088 | `sao_an_lan` | CRITICAL | Left arm (viewer's right) ends in a wrong-handed / inverted 4-digit hand: with the palm facing the viewer in a "shh" gesture, a blackened thumb-like digit protrudes on the viewer's left (pinky side) instead of the viewer's right, with only 1 curled finger to the right of the raised finger and no thumb on the radial side. |
| #0136 | `nghe_hong_dau` | MINOR | Non-anatomical prop artifact: the clay teapot she pours from has two spouts (one pouring tea downward, a second spout jutting out to the right). Both hands are anatomically clean (5 digits each, correct handedness). |

## Verified Clean (Zoomed-In False Positives & Intentional Multi-Person Hands)

- `#0003` `mac_quy_khu`, `#0005` `so_ngoc_ho`, `#0006` `tham_chieu_anh`, `#0007` `to_cam_loan`, `#0008` `bui_phieu_binh`, `#0009` `cat_luu_quang`, `#0012` `dam_da_hoa`, `#0021` `le_tieu_hon`, `#0027` `tan_tuyet_cam`, `#0031` `tham_tich_vu`, `#0035` `to_van_chieu`, `#0036` `tong_hong_tu`, `#0038` `tu_binh_quyen`, `#0039` `uc_diep_thanh`, `#0041` `ve_tinh_han`, `#0045` `can_tung_han`, `#0051` `dam_thanh_giang`, `#0052` `do_liet_co`, `#0055` `doan_hi_hoa`, `#0056` `dong_hong_lo`, `#0059` `ha_thinh_tung`, `#0061` `hach_anh_ha`, `#0069` `khau_thien_tu`, `#0083` `nhiep_tan_sa`, `#0087` `quan_hoai_son`, `#0094` `tong_thuy_vu`, `#0095` `tong_toa_van`, `#0096` `tram_tich_duong`, `#0103` `yen_hoi_do`, `#0107` `diep_to_quyen`, `#0117` `kha_trieu_phi`, `#0122` `lam_chieu_loan`, `#0124` `lien_thieu_nghi`, `#0125` `lieu_binh_lan`, `#0132` `ly_hong_sa`, `#0144` `pho_am_huong`, `#0148` `so_cuu_tieu`, `#0149` `so_han_y`, `#0153` `tan_tuyet_than`, `#0157` `than_van_cam`, `#0161` `to_mo_van`, `#0165` `vu_ngo_dong`, `#0169` `chuc_hieu_nghi`, `#0180` `khuong_luu_ly`, `#0185` `quyen_thanh_lam`, `#0189` `tieu_van_phong`, `#0194` `uy_dan_duong`, `#0195` `uy_thuong_dien`, `#0197` `yen_boi_ngoc`, `#0201` `ngo_the_dong`, `#0203` `pho_tieu_tuong`, `#0216` `do_thanh_tieu`: All checked at full `.webp` resolution; digit counts, handedness, shafts/blades/flutes, and faces are clean.
- Intentional off-screen second-person hands (verified clean anatomy and clearly separate sleeves/arms entering from frame edge):
  - `#0015` `gia_hoi_xuan`: Patient's upturned left wrist/hand entering from bottom-left for pulse/healing check.
  - `#0070` `kim_van_ly`: Recipient's upturned left hand/sleeve entering from bottom-left to receive coin.
  - `#0182` `lam_khe_ngon`: Interlocutor's left hand reaching across the desk from bottom-left.

## Summary

- **Total portraits inspected:** 216 (`#0001`–`#0216` across `p0_sheet_001.jpg`–`p0_sheet_024.jpg`)
- **CRITICAL anatomical defects:** 2 (`#0062` `ham_tan_chung`, `#0088` `sao_an_lan`)
- **MINOR prop/non-anatomical artifacts:** 1 (`#0136` `nghe_hong_dau`)
- **Clean:** 213 portraits
