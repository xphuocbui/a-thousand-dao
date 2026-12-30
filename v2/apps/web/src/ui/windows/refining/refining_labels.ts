/**
 * Localized grade and affix labels for Refining & Alchemy (`refining/`).
 */

/** The 5 artifact grades of `items_artifacts.json` (`Phàm` .. `Cực`), indexed by wire grade. */
export const GRADE_LABELS: ReadonlyArray<{
  readonly idx: number;
  readonly vi: string;
  readonly en: string;
  readonly zh: string;
  readonly barColorVar: string;
  readonly textColorVar: string;
}> = [
  { idx: 0, vi: "Phàm Phẩm", en: "Phàm (Common)", zh: "凡品", barColorVar: "var(--ttd-rarity-bar-0)", textColorVar: "var(--ttd-rarity-0)" },
  { idx: 1, vi: "Hạ Phẩm", en: "Hạ (Low)", zh: "下品", barColorVar: "var(--ttd-rarity-bar-1)", textColorVar: "var(--ttd-rarity-1)" },
  { idx: 2, vi: "Trung Phẩm", en: "Trung (Mid)", zh: "中品", barColorVar: "var(--ttd-rarity-bar-2)", textColorVar: "var(--ttd-rarity-2)" },
  { idx: 3, vi: "Thượng Phẩm", en: "Thượng (High)", zh: "上品", barColorVar: "var(--ttd-rarity-bar-3)", textColorVar: "var(--ttd-rarity-3)" },
  { idx: 4, vi: "Cực Phẩm", en: "Cực (Peak)", zh: "极品", barColorVar: "var(--ttd-rarity-bar-4)", textColorVar: "var(--ttd-rarity-4)" },
];

/** Display names of the F4 affix words. */
export const AFFIX_DISPLAY_LABELS: Readonly<Record<string, { readonly en: string; readonly vi: string; readonly zh: string }>> = {
  liet: { en: "Fierce (ATK)", vi: "Liệt (Công)", zh: "烈（攻）" },
  thiet_bich: { en: "Iron Wall (DEF)", vi: "Thiết Bích (Thủ)", zh: "铁壁（防）" },
  chi_mang: { en: "Crit Strike", vi: "Chí Mạng", zh: "暴击" },
  pha_sat: { en: "Slaying Break", vi: "Phá Sát", zh: "破煞" },
  xuyen_giap: { en: "Armor Pierce", vi: "Xuyên Giáp", zh: "穿甲" },
  kim_than: { en: "Golden Body", vi: "Kim Thân", zh: "金身" },
  linh: { en: "Spirit Surge", vi: "Linh", zh: "灵" },
  cuong_cong: { en: "Heavy Strike", vi: "Cường Công", zh: "强攻" },
  pha_khang: { en: "Resist Break", vi: "Phá Kháng", zh: "破抗" },
  tich_the: { en: "Momentum", vi: "Tích Thế", zh: "积势" },
  kien: { en: "Stalwart", vi: "Kiên", zh: "坚" },
  tinh_tam: { en: "Calm Mind", vi: "Tĩnh Tâm", zh: "静心" },
  hoi_linh: { en: "Qi Recovery", vi: "Hồi Linh", zh: "回灵" },
  ho_the: { en: "Body Ward", vi: "Hộ Thể", zh: "护体" },
  an_hon: { en: "Soul Guard", vi: "An Hồn", zh: "安魂" },
  ho_than: { en: "Ward Shield", vi: "Hộ Thân", zh: "护身" },
  tu_khi: { en: "Gather Qi", vi: "Tụ Khí", zh: "聚气" },
  duong_sinh: { en: "Nourish Life", vi: "Dưỡng Sinh", zh: "养生" },
  hoi_huyet: { en: "HP Regen", vi: "Hồi Huyết", zh: "回血" },
  truong_ton: { en: "Longevity", vi: "Trường Tồn", zh: "长存" },
  tat_phat: { en: "Swift Strike", vi: "Tất Phát", zh: "疾发" },
  ngu_thu: { en: "Beast Command", vi: "Ngự Thú", zh: "御兽" },
  phuc_duyen: { en: "Karma Luck", vi: "Phúc Duyên", zh: "福缘" },
};
