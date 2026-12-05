# Stage 6 World-Depth Run — Archive Summary
Historical Stage 6 parallel world-depth authoring, checkpoint, review, and serial-merge files (`294` files) are packed losslessly in [`stage6-archive.bundle.json.gz`](stage6-archive.bundle.json.gz).

## Archive Contents
- **Total files packed:** `294` (100% exact UTF-8 content preserved under `files["<filename>"]`)
- **Control & serial batch files (`_*`):** `13` — `_brief-record.md`, `_brief-review.md`, `_brief-serial.md`, `_jobs.json`, `_run.md`, `_serial-b01.done`, `_serial-b01.md`, `_serial-b02.done`, `_serial-b02.md`, `_serial-b03.done`, `_serial-b03.md`, `_serial-b04.done`, `_serial-b04.md`
- **Sect / group units:** `58`

### Extraction
```bash
python -I -c "import gzip,json,sys; d=json.load(gzip.open('production/plans/stage6-archive.bundle.json.gz','rt',encoding='utf-8'))['files']; print(d[sys.argv[1]])" _run.md
```

## Units Covered
|Unit|Plan|Checkpoint|Review|Done|Reviewed|
|---|---|---|---|---|---|
|`bach_vu`|Y|Y|Y|Y|Y|
|`bang_tam`|Y|—|Y|—|—|
|`binh_thuy`|Y|Y|Y|Y|Y|
|`chan_kim`|Y|Y|Y|Y|Y|
|`chuc_ha`|Y|Y|Y|Y|Y|
|`clans`|Y|Y|Y|Y|Y|
|`coc_vu`|Y|Y|Y|Y|Y|
|`cung_tinh`|Y|Y|Y|Y|Y|
|`cuu_cao`|Y|Y|Y|Y|Y|
|`da_quang`|Y|Y|Y|Y|Y|
|`demonic`|Y|Y|Y|Y|Y|
|`ham_nguyet`|Y|Y|Y|Y|Y|
|`hermits-sages`|Y|Y|Y|Y|Y|
|`ho_lam`|Y|Y|Y|Y|Y|
|`hoa_cai`|Y|Y|Y|Y|Y|
|`hoa_tinh`|Y|Y|Y|Y|Y|
|`hong_dau`|Y|Y|Y|Y|Y|
|`hong_lo`|Y|Y|Y|Y|Y|
|`lac_ha`|Y|Y|Y|Y|Y|
|`lang_dao`|Y|Y|Y|Y|Y|
|`lanh_giang`|Y|Y|Y|Y|Y|
|`le_hoa`|Y|Y|Y|Y|Y|
|`le_tuyen`|Y|Y|Y|Y|Y|
|`loose-north`|Y|Y|Y|Y|Y|
|`loose-south`|Y|Y|Y|Y|Y|
|`market-folk`|Y|Y|Y|Y|Y|
|`minh_loan`|Y|Y|Y|Y|Y|
|`muc_van`|Y|Y|Y|Y|Y|
|`nam_pho`|Y|Y|Y|Y|Y|
|`ngao_tuyet`|Y|Y|Y|Y|Y|
|`nhan_tran`|Y|Y|Y|Y|Y|
|`nhan_van`|Y|Y|Y|Y|Y|
|`phan_vu`|Y|Y|Y|Y|Y|
|`phat_y`|Y|Y|Y|Y|Y|
|`phuong_minh`|Y|Y|Y|Y|Y|
|`serial-b05`|Y|—|—|Y|—|
|`serial-b06`|Y|—|—|Y|—|
|`suong_tung`|Y|Y|Y|Y|Y|
|`tam_kiem`|Y|Y|Y|Y|Y|
|`thai_chi`|Y|Y|Y|Y|Y|
|`thien_bao`|Y|Y|Y|Y|Y|
|`thien_xu`|Y|Y|Y|Y|Y|
|`thinh_vu`|Y|Y|Y|Y|Y|
|`thoi_tinh`|Y|Y|Y|Y|Y|
|`thu_phan`|Y|Y|Y|Y|Y|
|`thuy_vi`|Y|Y|Y|Y|Y|
|`trac_anh`|Y|Y|Y|Y|Y|
|`tran_sa`|Y|Y|Y|Y|Y|
|`truc_thuc`|Y|Y|Y|Y|Y|
|`tuan_tung`|Y|Y|Y|Y|Y|
|`tung_dao`|Y|Y|Y|Y|Y|
|`van_hac`|Y|Y|Y|Y|Y|
|`van_khoi`|Y|Y|Y|Y|Y|
|`vong_trieu`|Y|Y|Y|Y|Y|
|`vu_an`|Y|Y|Y|Y|Y|
|`vu_linh`|Y|Y|Y|Y|Y|
|`xuyen_lam`|Y|Y|Y|Y|Y|
|`yen_quang`|Y|Y|Y|Y|Y|
