#!/usr/bin/env python3
"""Wave 5 localization overlay for The Way (Đạo) combat effects (293 effects across 16 Ways).

Auto-discovered by `tools/design/dao/merge_waves.py`.
"""
from __future__ import annotations

L10N_VI_EFFECTS: dict[str, dict[str, str]] = {
    # --- 1. bi_ngan ---
    "Flower without Leaves": {
        "name": "Hoa Không Lá",
        "summary": "Đòn Hỏa và Hỗn Độn của ngươi tự điều chỉnh theo kháng yếu hơn của địch, chuyển hóa áp lực giữa hai hệ.",
    },
    "Lily Root": {
        "name": "Căn Bỉ Ngạn",
        "summary": "Đòn Hỗn Độn gây 2 tầng Thiêu Đốt trong 6 nhịp và đòn Hỏa gây 2 tầng Độc trong 6 nhịp.",
    },
    "Blooming in Autumn": {
        "name": "Thu Hoa Nở Rộ",
        "summary": "Sau 30 giây giao chiến, đòn Hỏa và Hỗn Độn của ngươi gây L5 +12.",
    },
    "To the Other Shore": {
        "name": "Sang Bỉ Ngạn",
        "summary": "Mỗi trận một lần khi còn 15% sinh lực, tự động thi triển thoát thân với +30 pp tỷ lệ thoát.",
    },
    "Ferryman's Fee": {
        "name": "Tiền Đò",
        "summary": "Thoát thân thất bại hồi phục 10% sinh lực tối đa.",
    },
    "Mist on the River": {
        "name": "Sương Trên Sông",
        "summary": "Kẻ truy đuổi không thể làm giảm tỷ lệ thoát thân của ngươi; nhận +12 pp tỷ lệ thoát.",
    },
    "Forget": {
        "name": "Vong Xuyên",
        "summary": "Mỗi 9 giây, gây Câm Lặng lên dạng chiêu thức được lắp nhiều nhất của địch trong 2 nhịp.",
    },
    "Lost Thread": {
        "name": "Đứt Mối Tơ",
        "summary": "Đòn hồn kích của ngươi đẩy lùi đồng hồ chiêu thức kế tiếp của địch thêm 0.3 giây (có suy giảm).",
    },
    "Meng's Soup": {
        "name": "Canh Mạnh Bà",
        "summary": "Lời nguyền đầu tiên ngươi đặt mỗi trận kéo dài thêm 2 nhịp.",
    },
    "Enlightened at the Edge": {
        "name": "Ngộ Đạo Nơi Bờ Vực",
        "summary": "Mỗi trận thắng sau khi rơi xuống dưới 15% sinh lực tăng tiến độ lĩnh ngộ và giảm 5 tâm ma.",
    },
    "Unafraid": {
        "name": "Vô Úy",
        "summary": "Khi dưới 30% sinh lực, hiệu ứng Câm Lặng và Hoảng Sợ trên ngươi kết thúc sớm hơn (+20 kháng trạng thái).",
    },
    "See the Shore": {
        "name": "Trông Thấy Bờ Kia",
        "summary": "Tăng +1 pp tỷ lệ đột phá sau khi thắng một trận ở mức dưới 15% sinh lực.",
    },
    "Red Petals": {
        "name": "Cánh Hoa Đỏ",
        "summary": "Mỗi 10% sinh lực tối đa đã mất sinh ra 1 Cánh Hoa; khi gục ngã mỗi Cánh Hoa nổ thành sát thương Hỏa lên địch.",
    },
    "Petal Shield": {
        "name": "Thuẫn Cánh Hoa",
        "summary": "Mỗi Cánh Hoa đã mọc ban hộ thuẫn thân thể bằng 2% sinh lực tối đa.",
    },
    "Early Bloom": {
        "name": "Nở Sớm",
        "summary": "Mỗi trận một lần khi đủ 5 Cánh Hoa, phóng ngay 2 Cánh Hoa thành vụ nổ Hỏa.",
    },
    "Death and Awakening, One Shore": {
        "name": "Sinh Tử Đồng Ngạn",
        "summary": "Cánh Hoa Đỏ nổ khi kích hoạt khước từ gục ngã thay vì lúc tàn cuộc và cứu ngươi một lần. Đánh đổi: Hồi phục sinh lực bị suy giảm 100 (giảm một nửa).",
    },
    "The Far-Shore Flower Blooms": {
        "name": "Bỉ Ngạn Hoa Khai",
        "summary": "Cánh Hoa Đỏ mọc nhanh gấp đôi (mỗi 5% sinh lực tối đa đã mất) và nổ mạnh hơn. Đánh đổi: Sinh lực tối đa giảm 30%.",
    },
    "River without Return": {
        "name": "Sông Không Quay Lại",
        "summary": "Vong Xuyên kích hoạt mỗi 6 giây thay vì mỗi 9 giây. Đánh đổi: Ngươi không thể gây lời nguyền nào ngoài Câm Lặng của Vong Xuyên.",
    },
    "The Other Shore": {
        "name": "Bỉ Ngạn",
        "summary": "Sang Bỉ Ngạn luôn thành công khi kích hoạt. Đánh đổi: Trận bỏ chạy bị tính như thất bại khi tính tâm ma, nhân đôi.",
    },

    # --- 2. chuong ---
    "One Palm Fells a Mountain": {
        "name": "Nhất Chưởng Phá Sơn",
        "summary": "Chưởng kích hệ Lực của ngươi bỏ qua đỡ đòn và đẩy lùi đồng hồ chiêu thức kế tiếp của địch 0.5 giây (mỗi 3 giây một lần).",
    },
    "Weighty": {
        "name": "Trầm Trọng",
        "summary": "Chưởng pháp chậm của ngươi gây L5 +12.",
    },
    "Shockwave": {
        "name": "Chấn Ba",
        "summary": "Khi chưởng kích phá vỡ hộ thuẫn thế trận, gây 1 tầng Loạn Khí.",
    },
    "Palm Wind": {
        "name": "Chưởng Phong",
        "summary": "Mỗi đòn chưởng kích ban 1 tầng tăng ích Phong trong 4 nhịp; khi có từ 10 tầng Phong trở lên, chưởng kích còn gây 2 tầng bất lợi Phong.",
    },
    "Wind Pressure": {
        "name": "Phong Áp",
        "summary": "Chưởng kích của ngươi xuyên qua né tránh của địch (+8 chính xác cho chưởng kích).",
    },
    "Light Palm": {
        "name": "Khinh Chưởng",
        "summary": "Chưởng pháp nhanh tiêu hao ít hơn 20% linh lực khi ngươi giữ từ 5 tầng tăng ích Phong trở lên.",
    },
    "Internal Injury": {
        "name": "Nội Thương",
        "summary": "Chưởng kích của ngươi găm Nội Thương xuyên qua hộ thuẫn, phát nổ mỗi 3 giây thành sát thương Lực không thể đỡ.",
    },
    "Shaken Meridians": {
        "name": "Chấn Kinh Mạch",
        "summary": "Khi Nội Thương phát nổ, gây 2 tầng Trệ Khí lên mục tiêu.",
    },
    "Deep Palm": {
        "name": "Thâm Chưởng",
        "summary": "Chưởng kích lên địch đang mang Nội Thương xuyên +10 kháng Lực.",
    },
    "Burning Palm": {
        "name": "Phần Chưởng",
        "summary": "Chưởng kích gây 3 tầng Thiêu Đốt trong 6 nhịp và tăng +1% tốc độ chưởng pháp mỗi 5 tầng Thiêu Đốt trên địch (tối đa +30%).",
    },
    "Hot Palm Hands": {
        "name": "Chích Chưởng",
        "summary": "Chí mạng chưởng kích gây thêm 5 tầng Thiêu Đốt trong 6 nhịp.",
    },
    "Branded": {
        "name": "Lạc Ấn",
        "summary": "Mục tiêu mang từ 30 tầng Thiêu Đốt trở lên chịu L5 +12 từ chưởng kích của ngươi.",
    },
    "A Thousand Hands": {
        "name": "Thiên Thủ",
        "summary": "Mỗi đòn chưởng kích thứ 5 tung thêm một đòn kích phát chưởng hệ Lực (hệ số 0.6).",
    },
    "Rhythm of Palms": {
        "name": "Chưởng Vận",
        "summary": "Các đòn chưởng kích liên tiếp trong 2 giây tích tụ thế công: L5 +2 mỗi tầng (tối đa +20).",
    },
    "Open Hand": {
        "name": "Khai Chưởng",
        "summary": "Đòn đánh thường của ngươi đánh ra như chưởng kích (+15% sát thương và tốc độ đánh thường).",
    },
    "One Palm, a Mountain Falls": {
        "name": "Nhất Chưởng Sơn Băng",
        "summary": "Nội Thương phát nổ mỗi 2 giây gây gấp đôi sát thương Lực tích trữ xuyên hộ thuẫn. Đánh đổi: Sát thương trực tiếp của chưởng kích giảm 30% (L2 -30).",
    },
    "Thousand-Hand Body": {
        "name": "Thiên Thủ Chi Thân",
        "summary": "Có thể lắp thêm 2 chưởng pháp nhanh và tăng +25% tốc độ chưởng pháp nhanh. Đánh đổi: Không thể lắp chiêu thức chậm và đánh thường giảm 50% sát thương.",
    },
    "Palm of the Furnace": {
        "name": "Hồng Lô Chưởng",
        "summary": "Đánh trúng bằng chưởng mỗi 3 giây sẽ đóng băng đồng hồ lô tầng Thiêu Đốt trên mục tiêu (tối đa 60). Đánh đổi: Đòn Hỏa không phải chưởng giảm 30% sát thương (L2 -30).",
    },
    "Empty Hand": {
        "name": "Không Thủ",
        "summary": "Chưởng kích gây L5 +15 mỗi ô chiêu thức trống (mô phỏng +30 L5 khi tay không). Đánh đổi: Không thể trang bị pháp bảo vũ khí.",
    },

    # --- 3. co ---
    "Walk Alone": {
        "name": "Độc Hành",
        "summary": "Khi không mang đồng hành, đòn đánh của ngươi gây L5 +15.",
    },
    "Lone Wolf": {
        "name": "Cô Lang",
        "summary": "Khi không mang đồng hành, tăng +10% tốc độ chiêu thức.",
    },
    "No One to Save": {
        "name": "Không Người Để Cứu",
        "summary": "Khi không mang đồng hành, ở mức sinh lực thấp tung ra một đòn phản kích cuối cùng.",
    },
    "Rogue Cultivator": {
        "name": "Tán Tu",
        "summary": "Khi không gia nhập tông môn, tốc độ học công pháp nhanh hơn 20% và đòn đánh gây +10% sát thương.",
    },
    "Nobody's Disciple": {
        "name": "Vô Môn Vô Phái",
        "summary": "Khi không có tông môn, giá thị trường không bao giờ bị đội lên bởi thù oán tông môn.",
    },
    "Wanderer's Luck": {
        "name": "Vận Tán Tu",
        "summary": "Khi không có tông môn, tăng +10% cơ duyên trên đường du hành.",
    },
    "The Lone Star": {
        "name": "Cô Tinh",
        "summary": "Mỗi mùa không có đồng hành hay tông môn tích tụ Cô Độc (tối đa 40): +0.5% sát thương chí mạng và +0.1 pp tỷ lệ chí mạng mỗi tầng.",
    },
    "Solitary Season": {
        "name": "Mùa Cô Tịch",
        "summary": "Cô Độc tích tụ nhanh gấp đôi trong các mùa bế quan.",
    },
    "Ill-Starred": {
        "name": "Sát Tinh",
        "summary": "Chí mạng của ngươi gây +15% sát thương chí mạng lên địch có đồng minh hoặc đồng hành trợ chiến.",
    },
    "The Lone Blade": {
        "name": "Độc Đao",
        "summary": "Khi chỉ trang bị đúng một pháp bảo vũ khí, nhân đôi cộng thêm công kích của pháp bảo đó (+20 L1).",
    },
    "Light Pack": {
        "name": "Hành Trang Nhẹ",
        "summary": "Khi chỉ trang bị một pháp bảo, thần thức dư ra gia cố kháng hồn kích (+10 kháng hồn).",
    },
    "Blade Remembers": {
        "name": "Đao Khắc Hồn",
        "summary": "Vũ khí đơn độc của ngươi tăng +1% công kích mỗi tu sĩ đã đánh bại (tối đa +20%).",
    },
    "Cold Heart": {
        "name": "Lãnh Tâm",
        "summary": "Miễn nhiễm tâm ma từ bi thương và mất mát; hiệu ứng Hoảng Sợ và Mê Hoặc vô hiệu với ngươi.",
    },
    "Indifference": {
        "name": "Mạc Nhiên",
        "summary": "Hiệu ứng Mê Hoặc nhắm vào ngươi bị khước từ.",
    },
    "Frost Gaze": {
        "name": "Ánh Nhìn Băng Giá",
        "summary": "Đợt bùng nổ mở màn của địch bị làm cùn (-15% sát thương nhận trong 3 giây đầu).",
    },
    "Alone under Heaven": {
        "name": "Thiên Hạ Độc Tôn",
        "summary": "Độc Hành tăng lên L5 +35 và ban +10% sinh lực tối đa. Đánh đổi: Ngươi không bao giờ có thể gắn đồng hành hay gia nhập tông môn.",
    },
    "Lone Star of Calamity": {
        "name": "Cô Sát Tinh",
        "summary": "Cô Độc không còn giới hạn, ban tinh thông chí mạng bền vững. Đánh đổi: Cơ duyên gặp gỡ NPC thân thiện giảm một nửa.",
    },
    "Blade and Shadow": {
        "name": "Đao Ảnh Đồng Hành",
        "summary": "Cộng thêm công kích của Độc Đao tăng lên +200% (+40 L1). Đánh đổi: Ngươi chỉ có thể trang bị duy nhất một pháp bảo bất kỳ (không giáp).",
    },

    # --- 4. hoa_lac ---
    "Falling with Intent": {
        "name": "Lạc Hoa Hữu Ý",
        "summary": "Trong 20 giây đầu, đòn chí mạng của ngươi tung ra 3 đòn kích phát Cánh Hoa (hệ số 0.15 mỗi đòn).",
    },
    "First Petal": {
        "name": "Cánh Hoa Đầu",
        "summary": "Đòn chiêu thức đầu tiên trúng đích mỗi trận chắc chắn chí mạng.",
    },
    "Intent Shown": {
        "name": "Ý Hiện",
        "summary": "Mỗi lần chí mạng tăng +1% sát thương chí mạng trong trận (tối đa +20%).",
    },
    "Water Flows On": {
        "name": "Lưu Thủy Vô Tình",
        "summary": "Sau 20 giây, nhận +10 pp né tránh và mỗi lần né tránh hồi 1% sinh lực tối đa.",
    },
    "Let It Go": {
        "name": "Buông Bỏ",
        "summary": "Sau 20 giây, nhận +20 kháng trạng thái khi lời nguyền trượt qua ngươi.",
    },
    "Two Halves": {
        "name": "Lưỡng Bán",
        "summary": "Khi có cả Lạc Hoa Hữu Ý và Lưu Thủy Vô Tình, tinh chỉnh thời điểm chuyển pha và tăng +6% tốc độ chiêu thức.",
    },
    "Petal Rain": {
        "name": "Hoa Vũ",
        "summary": "Mỗi đòn chiêu thức tung ra các đòn kích phát Cánh Hoa tỷ lệ theo hồi chiêu (hệ số 0.12 mỗi đòn, trong hạn mức kích phát).",
    },
    "Wind-Borne": {
        "name": "Theo Gió Bay",
        "summary": "Đòn Cánh Hoa của ngươi gây 1 tầng bất lợi Phong trong 4 nhịp.",
    },
    "Thorned Petals": {
        "name": "Hoa Có Gai",
        "summary": "Mỗi đòn đánh thứ 3 gây 1 tầng Xuất Huyết lên địch.",
    },
    "Fading Bloom": {
        "name": "Tàn Hoa",
        "summary": "Khi lô tầng tăng ích có thời hạn kết thúc hoặc phai đi, mỗi tầng mất đi tích L5 +1 cho đòn kế tiếp (tối đa +30).",
    },
    "Lingering Colour": {
        "name": "Sắc Hoa Còn Vương",
        "summary": "Lô tầng tăng ích của ngươi tồn tại lâu hơn +25% trước khi bắt đầu phai.",
    },
    "Petals Fall Softly": {
        "name": "Hoa Rơi Nhẹ Nhàng",
        "summary": "Khi một lô tầng tăng ích kết thúc, hồi phục 1% sinh lực tối đa.",
    },
    "Lingering Scent": {
        "name": "Dư Hương",
        "summary": "Bất lợi và lời nguyền ngươi gây ra còn vương vấn sau khi hết hạn (+35% thời lượng trạng thái và sương dư âm).",
    },
    "Faint Trace": {
        "name": "Hương Thoảng",
        "summary": "Lời nguyền của ngươi kéo dài thêm +25% (trong giới hạn 5 nhịp).",
    },
    "Scent of Spring": {
        "name": "Hương Xuân",
        "summary": "Lượng hồi máu dư thừa lưu lại thành +0.5% hồi phục sinh lực tối đa trong 2 nhịp.",
    },
    "Beautiful Because It Falls": {
        "name": "Đẹp Vì Rơi Rụng",
        "summary": "Hoa Vũ tung thêm đòn kích phát Cánh Hoa ở mọi lần thi triển ngoài nhịp thường. Đánh đổi: Đòn đánh trực tiếp của chiêu thức giảm 40% sát thương (L2 -40).",
    },
    "Never Quite Gone": {
        "name": "Hương Không Dứt",
        "summary": "Dư Hương tăng lên +70% thời lượng trạng thái và tái áp dụng lời nguyền đang phai. Đánh đổi: Đòn đánh trực tiếp giảm 15% (L2 -15) do xung lực đầu dịu lại.",
    },
    "The Last Bloom": {
        "name": "Đóa Hoa Cuối",
        "summary": "Lượng tích L5 của Tàn Hoa mất giới hạn tối đa và cộng dồn tự do khi tăng ích phai dần. Đánh đổi: Tầng tăng ích mới nhận khởi đầu nhỏ hơn 30%.",
    },

    # --- 5. hoang ---
    "Imperial Majesty": {
        "name": "Hoàng Uy",
        "summary": "Kẻ địch có danh vọng thấp hơn gây sát thương bị suy giảm 10% lên ngươi và chịu Trì Hoãn trong 10 giây đầu.",
    },
    "Bow Before Me": {
        "name": "Cúi Đầu",
        "summary": "Đòn đánh đầu tiên của địch mỗi trận bị suy giảm 30%.",
    },
    "Unbending Crown": {
        "name": "Vương Miện Bất Khuất",
        "summary": "Hiệu ứng Hoảng Sợ và Mê Hoặc lên ngươi bị khước từ.",
    },
    "The Treasury": {
        "name": "Quốc Khố",
        "summary": "Thu 10% linh thạch kiếm được vào ngân khố riêng sinh lời 5% mỗi năm.",
    },
    "Royal Credit": {
        "name": "Ngự Tín",
        "summary": "Cửa hàng cho ngươi ghi nợ tối đa bằng thu nhập cả một mùa.",
    },
    "Spend to Rule": {
        "name": "Tán Tài Trị Thế",
        "summary": "Chi tiêu tiền từ ngân khố trước trận ban L4 +12.",
    },
    "Decree": {
        "name": "Thánh Chỉ",
        "summary": "Đầu trận ban bố Thánh Chỉ: làm chậm địch (3 tầng Trì Hoãn) và trì hoãn chiêu thức mở màn của địch 1.5 giây.",
    },
    "Quick Decree": {
        "name": "Cấp Chiếu",
        "summary": "Thánh Chỉ kích hoạt cả khi bị phục kích và gây Suy Tàn ngay đầu trận.",
    },
    "Long Decree": {
        "name": "Trường Chiếu",
        "summary": "Thánh Chỉ tồn tại lâu hơn (+25% thời lượng lời nguyền).",
    },
    "Receive Tribute": {
        "name": "Triều Cống",
        "summary": "Mỗi vùng nơi ngươi nắm quyền tối cao gửi một vật phẩm cống nạp hằng năm.",
    },
    "Lesser Tribute": {
        "name": "Tiểu Cống",
        "summary": "Các thôn làng được bảo hộ dâng linh thảo mỗi mùa.",
    },
    "Tribute of Arts": {
        "name": "Cống Phẩm Công Pháp",
        "summary": "Mỗi cảnh giới một lần, cống phẩm vùng bao gồm một bí tịch hiếm.",
    },
    "The Seat of Power": {
        "name": "Ngai Vàng",
        "summary": "Tại bản doanh quyền lực của ngươi, sát thương phải chịu bị suy giảm 25%.",
    },
    "Palace Array": {
        "name": "Cung Đình Đại Trận",
        "summary": "Trận pháp bảo vệ bản doanh không tốn chi phí duy trì.",
    },
    "Audience": {
        "name": "Thiết Triều",
        "summary": "Các NPC du hành tìm đến bản doanh mang theo cơ hội giao dịch và nhiệm vụ.",
    },
    "All under Heaven": {
        "name": "Phổ Thiên Chi Hạ",
        "summary": "Hoàng Uy làm suy giảm 20% sát thương mọi địch cùng cảnh giới bất kể danh vọng. Đánh đổi: Địch cảnh giới cao hơn gây thêm 15% sát thương lên ngươi (ngươi từ chối cúi đầu).",
    },
    "Son of Heaven": {
        "name": "Thiên Tử",
        "summary": "Ban bố hai Thánh Chỉ cùng lúc, mở màn trận bằng Trì Hoãn, Suy Tàn và Lộ Sơ Hở. Đánh đổi: Mỗi trận thua mất 20% ngân khố.",
    },

    # --- 6. kiep ---
    "Court Disaster": {
        "name": "Chiêu Kiếp",
        "summary": "Nhận tối đa 3 Thử Thách trước trận; thắng địch ngang hoặc hơn cảnh giới nhận Ấn Kiếp vĩnh viễn.",
    },
    "Easy Trial": {
        "name": "Tiểu Thử",
        "summary": "Bất lợi Thử Thách đầu tiên mỗi trận nhẹ đi một nửa.",
    },
    "Brave Heart": {
        "name": "Đảm Khí",
        "summary": "Chiến đấu dưới Thử Thách tự đặt ban L5 +16.",
    },
    "All or Nothing": {
        "name": "Được Ăn Cả Ngã Về Không",
        "summary": "Đánh cược đột phá với -10 pp tỷ lệ để nhận thêm 3 điểm kỹ năng nếu thành công.",
    },
    "Fall Softly": {
        "name": "Ngã Nhẹ",
        "summary": "Đột phá thất bại hao tổn ít hơn 25% thọ nguyên.",
    },
    "Try Again Sooner": {
        "name": "Sớm Thử Lại",
        "summary": "Thời gian chờ sau đột phá thất bại ngắn hơn 30%.",
    },
    "What Does Not Kill": {
        "name": "Bất Tử Tất Cường",
        "summary": "Thắng trận dưới 10% sinh lực trước địch ngang hoặc hơn cảnh giới nhận một Ấn Kiếp vĩnh viễn.",
    },
    "Aftermath Calm": {
        "name": "Kiếp Hậu Bình Tĩnh",
        "summary": "Sau khi sống sót qua thiên kiếp, nhận một mùa tăng +10% tốc độ tu luyện.",
    },
    "Lessons": {
        "name": "Bài Học Xương Máu",
        "summary": "Sau khi sống sót sau thất bại, gây +15% sát thương khi tái đấu kẻ địch đó.",
    },
    "Calamity Qi": {
        "name": "Kiếp Khí",
        "summary": "Sống sót qua cận tử (<25% sinh lực), khước từ gục ngã hoặc đợt thiên kiếp ban tầng Kiếp Nạn (tối đa 9): giảm 4% tiêu hao chiêu thức và L5 +5 mỗi tầng.",
    },
    "Tribulation Drinker": {
        "name": "Ẩm Lôi Kiếp",
        "summary": "Trong trận thiên kiếp, mỗi tia sét sống sót hồi đầy 5% linh lực tối đa.",
    },
    "Disaster Ward": {
        "name": "Hộ Kiếp",
        "summary": "Khi có từ 5 tầng Kiếp Nạn trở lên, nhận +25 kháng trạng thái.",
    },
    "Ten Thousand Trials": {
        "name": "Vạn Kiếp",
        "summary": "Giới hạn Ấn Kiếp tăng lên 60; khi có từ 30 Ấn trở lên nhận kháng mọi sát thương (+12 kháng).",
    },
    "Mark of Survival": {
        "name": "Ấn Sinh Tồn",
        "summary": "Mỗi lần vượt qua thiên kiếp nhận 2 Ấn Kiếp thay vì 1.",
    },
    "Trial Memory": {
        "name": "Ký Ức Kiếp Nạn",
        "summary": "Ấn Kiếp không bao giờ bị mất khi đột phá thất bại.",
    },
    "Every Calamity Makes You Stronger": {
        "name": "Mỗi Kiếp Một Mạnh",
        "summary": "Mỗi Ấn Kiếp tăng +0.5% sát thương (mô phỏng L2 +15 khi mang thương tích). Đánh đổi: Ngươi mất 6 Ấn Kiếp sau mỗi trận thua.",
    },
    "Walk Into the Storm": {
        "name": "Bước Vào Bão Tố",
        "summary": "Nhận tối đa 5 Thử Thách mỗi trận để hưởng L5 +30 và tích Ấn Kiếp nhanh. Đánh đổi: Ngươi bắt buộc phải nhận ít nhất 1 Thử Thách ở mọi trận dự liệu trước.",
    },
    "Heaven's Gambler": {
        "name": "Đánh Cược Với Trời",
        "summary": "Được Ăn Cả Ngã Về Không thưởng 5 điểm kỹ năng tự do khi đột phá thành công. Đánh đổi: Đánh cược thất bại mất 10% số Ấn Kiếp.",
    },
    "Calamity Incarnate": {
        "name": "Kiếp Thân Hóa Thành",
        "summary": "Mọi sự kiện Kiếp Khí ban 2 tầng và nâng giới hạn tầng lên 18. Đánh đổi: Sinh lực tối đa giảm 25%.",
    },

    # --- 7. lien ---
    "Out of the Mud": {
        "name": "Gần Bùn Chẳng Hôi",
        "summary": "Mỗi lần thanh tẩy ban L5 +4 trong 10 giây (cộng dồn tối đa +40).",
    },
    "Untouched": {
        "name": "Bất Nhiễm",
        "summary": "Mỗi lần thanh tẩy xóa thêm 1 tầng bất lợi.",
    },
    "Bloom in Dirt": {
        "name": "Nở Trong Bùn",
        "summary": "Khi mang từ 3 trạng thái khác nhau trở lên, hồi phục sinh lực tăng 50%.",
    },
    "Pure Water": {
        "name": "Thanh Thủy",
        "summary": "Mỗi 8 giây, tự động thanh tẩy tối đa 15 tầng bất lợi trên bản thân.",
    },
    "Purifying Heal": {
        "name": "Tịnh Hóa Hồi Sinh",
        "summary": "Đợt hồi máu phục hồi từ 5% sinh lực tối đa trở lên cũng thanh tẩy 2 tầng bất lợi.",
    },
    "Clean Breath": {
        "name": "Hơi Thở Trong Lành",
        "summary": "Miễn nhiễm Trệ Khí làm suy giảm hồi phục của ngươi.",
    },
    "Lotus Throne": {
        "name": "Liên Tọa",
        "summary": "Mỗi nhịp không bị chạm tới mọc 1 Cánh Sen (tối đa 9), tăng hộ thuẫn thế trận mỗi nhịp; đòn đánh trực tiếp vào sinh lực làm rụng 2 Cánh Sen.",
    },
    "Opening Petals": {
        "name": "Khai Liên",
        "summary": "Mở màn mỗi trận với 3 Cánh Sen Liên Tọa đã nở sẵn.",
    },
    "Closed Bud": {
        "name": "Nụ Khép",
        "summary": "Khi đủ 9 Cánh Sen, nhận +25 kháng trạng thái.",
    },
    "Lotus Seeds": {
        "name": "Hạt Sen",
        "summary": "Mỗi 6 giây kết 1 Hạt Sen (tối đa 5); khi rơi xuống dưới 35% sinh lực sẽ ăn 1 Hạt để hồi 12% sinh lực tối đa (tối đa 3 lần mỗi trận).",
    },
    "Seed Ready": {
        "name": "Hạt Sẵn Sàng",
        "summary": "Mở màn mỗi trận với 1 Hạt Sen sẵn sàng.",
    },
    "Bitter Heart": {
        "name": "Tâm Đắng",
        "summary": "Ăn một Hạt Sen cũng thanh tẩy 3 tầng bất lợi.",
    },
    "Calming Scent": {
        "name": "Hương Tịnh Tâm",
        "summary": "Mỗi 3 giây, gây 1 tầng Trì Hoãn lên địch để làm dịu nhịp đánh của nó.",
    },
    "Clear Mind in Battle": {
        "name": "Tâm Tịnh Trong Trận",
        "summary": "Tâm ma sinh ra từ chiến đấu giảm 30%.",
    },
    "Soothing": {
        "name": "An Thần",
        "summary": "Hiệu ứng Hoảng Sợ và Mê Hoặc không thể bám vào ngươi.",
    },
    "Untouched by the Mud": {
        "name": "Xuất Ư Nê Bất Nhiễm",
        "summary": "Tự động thanh tẩy 3 tầng bất lợi mỗi nhịp, nuôi dưỡng Gần Bùn Chẳng Hôi. Đánh đổi: Đòn đánh của ngươi giảm 25% sát thương (L2 -25).",
    },
    "Blue Lotus Throne": {
        "name": "Thanh Liên Bảo Tọa",
        "summary": "Liên Tọa mọc 2 Cánh Sen mỗi nhịp không bị chạm tới, tối đa 15 Cánh. Đánh đổi: Chiêu thức tiêu hao thêm 20% linh lực.",
    },
    "Seed of Rebirth": {
        "name": "Liên Tử Tái Sinh",
        "summary": "Ở bước gục ngã, tiêu thụ toàn bộ Hạt Sen đã kết để khước từ gục ngã và hồi 12% mỗi Hạt. Đánh đổi: Hạt Sen kết chậm hơn (mỗi 9 giây thay vì 6 giây).",
    },
    "Heart of the Lotus": {
        "name": "Liên Tâm",
        "summary": "Miễn nhiễm tâm ma trong trận và nhận +40 kháng trạng thái. Đánh đổi: Đòn đánh của ngươi giảm 15% sát thương (L2 -15).",
    },

    # --- 8. phe ---
    "Swallow Heaven": {
        "name": "Thôn Thiên",
        "summary": "Đòn hệ Lực của ngươi hút trực tiếp 1.5% linh lực tối đa của địch về cho ngươi (mỗi nhịp một lần).",
    },
    "Sip": {
        "name": "Hớp Khí",
        "summary": "Đánh trúng địch đang trên 80% linh lực đốt thêm 1% linh lực tối đa của nó chuyển cho ngươi.",
    },
    "Waterlogged Prey": {
        "name": "Con Mồi Kiệt Khí",
        "summary": "Mục tiêu ở mức 0 linh lực chịu L5 +15 từ đòn đánh của ngươi.",
    },
    "Digest": {
        "name": "Tiêu Hóa",
        "summary": "Mỗi tu sĩ ngang hoặc hơn cảnh giới bị đánh bại tăng vĩnh viễn +1% chỉ số cốt lõi cao nhất của ngươi (tối đa +10% mỗi cảnh giới).",
    },
    "Aftertaste": {
        "name": "Dư Vị",
        "summary": "Trong 10 giây đầu trận, hồi phục linh lực của ngươi tăng thêm +0.01/giây.",
    },
    "Eat the Core": {
        "name": "Nuốt Yêu Đan",
        "summary": "Nuốt nội đan yêu thú mang lại thêm 25% dưỡng chất.",
    },
    "Hunger": {
        "name": "Đói Khát",
        "summary": "Mỗi nhịp không đánh trúng chiêu thức tích 1 tầng Đói Khát (tối đa 15); đòn chiêu thức kế tiếp tiêu thụ hết để nhận L5 +4 và +1% hút sinh lực mỗi tầng.",
    },
    "Starved": {
        "name": "Cồn Cào",
        "summary": "Khi linh lực dưới 30%, nhận +8% hút sinh lực.",
    },
    "Feeding Frenzy": {
        "name": "Cuồng Thực",
        "summary": "Sau khi tiêu thụ từ 8 tầng Đói Khát trở lên, nhận L5 +15 trong 4 giây.",
    },
    "Poison Is Food": {
        "name": "Độc Tố Là Lương Thực",
        "summary": "Chuyển hóa đan độc tích tụ thành L5 chiến đấu (tối đa +25 L5) trong khi giữ độc tố trong người.",
    },
    "Overdose Tolerance": {
        "name": "Kháng Dược Quá Liều",
        "summary": "Ngưỡng phạt đan độc của ngươi tăng thêm 15%.",
    },
    "Chew the Dregs": {
        "name": "Nhai Bã Đan",
        "summary": "Đan dược luyện hỏng vẫn có thể nuốt để nhận nửa hiệu quả.",
    },
    "Devour Soul": {
        "name": "Phệ Hồn",
        "summary": "Mỗi đòn hồn kích bào mòn kháng hồn của địch -3 (cộng dồn tối đa -24) và cường hóa hồn kích của ngươi.",
    },
    "Soul Belch": {
        "name": "Ợ Hồn",
        "summary": "Sau khi đánh trúng từ 4 đòn hồn kích trở lên, tăng +12% tốc độ chiêu thức.",
    },
    "Taste of Fear": {
        "name": "Vị Sợ Hãi",
        "summary": "Mỗi đòn hồn kích thứ 3 gây 1 tầng Tán Hồn.",
    },
    "Everything Is Food": {
        "name": "Vạn Vật Giai Thực",
        "summary": "Nhận +15% hút sinh lực trên mọi đòn đánh vì mọi vết thương đều nuôi dưỡng ngươi. Đánh đổi: Ngươi không thể hồi phục sinh lực hay nhận hồi máu từ bên ngoài (-100% lượng hồi nhận).",
    },
    "Swallowing Heaven": {
        "name": "Thôn Thiên Thực Địa",
        "summary": "Khi địch rơi xuống dưới 10% linh lực, xuyên qua 40% hộ thuẫn thế trận và rút cạn dự trữ còn lại. Đánh đổi: Hộ thuẫn của ngươi tốn thêm 30% linh lực.",
    },
    "Bottomless Hunger": {
        "name": "Đói Khát Vô Đáy",
        "summary": "Giới hạn Đói Khát tăng từ 15 lên 25 cho những cú cắn khổng lồ. Đánh đổi: Khi Đói Khát vượt quá 10, hồi phục sinh lực của ngươi bị suy giảm 75%.",
    },
    "The Poison Saint's Gut": {
        "name": "Phúc Của Độc Thánh",
        "summary": "Đan độc ngừng gây hại cho ngươi và Độc Tố Là Lương Thực vọt lên L5 +45. Đánh đổi: Sinh lực tối đa và linh lực tối đa giảm 25% do chứa độc thô.",
    },

    # --- 9. quy ---
    "Ghost Servant": {
        "name": "Quỷ Bộc",
        "summary": "Thu phục một đồng hành quỷ hồn có đòn đánh là Hồn kích xuyên qua hộ thuẫn thông thường.",
    },
    "Restless Servant": {
        "name": "Quỷ Bộc Bất An",
        "summary": "Đồng hành của ngươi lao vào giao chiến sớm hơn (+15% tốc độ đồng hành).",
    },
    "Chill Touch": {
        "name": "Âm Hàn Chi Xúc",
        "summary": "Mỗi đòn đánh thứ 4 của đồng hành gây 1 tầng Tán Hồn.",
    },
    "Possess": {
        "name": "Nhập Hồn",
        "summary": "Đòn hồn kích của ngươi Nhập Hồn vào địch (hồi 8 giây), phản lại 30% đòn đánh kế tiếp của nó về chính nó.",
    },
    "Lingering Presence": {
        "name": "Ám Ảnh Đeo Bám",
        "summary": "Kẻ địch bị Nhập Hồn chịu thời lượng lời nguyền dài hơn +25%.",
    },
    "Puppet's Fumble": {
        "name": "Rối Loạng Choạng",
        "summary": "Khi đánh trúng hồn kích, gây Thở Gấp khiến chiêu thức địch tốn thêm 25% linh lực.",
    },
    "Haunt": {
        "name": "Oán Ám",
        "summary": "Thất bại để lại lời nguyền ám ảnh lên kẻ thắng: -5% khí vận trong một năm và rút sinh lực đầu trận.",
    },
    "Curse on the Killer": {
        "name": "Nguyền Kẻ Sát Nhân",
        "summary": "Lời nguyền ngươi đặt lên địch kháng lại việc bị thanh tẩy (curse_fast).",
    },
    "Ghostly Wail": {
        "name": "Quỷ Khóc",
        "summary": "Khi rơi xuống dưới 30% sinh lực, gây Suy Tàn lên địch (mỗi trận một lần).",
    },
    "Ghost Fire": {
        "name": "Quỷ Hỏa",
        "summary": "Đòn hồn kích của ngươi nhóm lên Quỷ Hỏa, thiêu đốt mục tiêu bằng các nhịp hồn nối tiếp (mỗi 3 giây một lần).",
    },
    "Cold Glow": {
        "name": "Lãnh Quang",
        "summary": "Sau khi đánh trúng hồn kích, nhận +10 kháng hồn trong 4 giây.",
    },
    "Will-o'-Wisp Lure": {
        "name": "Ma Trơi Dẫn Lối",
        "summary": "Đòn hồn kích gây Mất Thế trong 1 nhịp, tước bỏ né tránh của địch.",
    },
    "Open the Ghost Gate": {
        "name": "Mở Quỷ Môn",
        "summary": "Mỗi 5 giây một cô hồn bước ra từ Quỷ Môn tung đòn kích phát hồn (hệ số 0.35).",
    },
    "Ghost Month": {
        "name": "Tháng Cô Hồn",
        "summary": "Trong tháng Bảy âm lịch, hồn kích của ngươi tăng +15% uy lực.",
    },
    "Shut the Gate": {
        "name": "Đóng Quỷ Môn",
        "summary": "Sát thương hồn kích ngươi phải chịu bị suy giảm 15%.",
    },
    "The Dead Fight for You": {
        "name": "Vong Hồn Chiến Đấu Thay Ngươi",
        "summary": "Tỷ lệ sức mạnh đồng hành quỷ tăng lên (+30% sức mạnh đồng hành) và đòn đánh của nó kích hoạt Nhập Hồn. Đánh đổi: Ngươi không thể tự lắp hồn kỹ.",
    },
    "Netherworld": {
        "name": "U Minh Giới",
        "summary": "Quỷ Môn và đòn đồng hành tự do nhóm Quỷ Hỏa (+25% x_soul). Đánh đổi: Đòn đánh không phải hồn kích giảm 30% sát thương (L2 -30).",
    },
    "Puppet of the Dead": {
        "name": "Khôi Lỗi Vong Hồn",
        "summary": "Nhập Hồn phản lại 60% đòn đánh của địch về chính kẻ tấn công. Đánh đổi: Thời gian khóa tái áp dụng Nhập Hồn kéo dài thành 12 giây.",
    },
    "Undying Grudge": {
        "name": "Oán Hận Bất Diệt",
        "summary": "Oán Ám kích hoạt cả khi bỏ chạy hoặc hòa trận và rút 2% sinh lực tối đa; khi gục ngã tung một lời nguyền hồn cuối cùng. Đánh đổi: Sinh lực tối đa giảm 25%.",
    },

    # --- 10. tam ---
    "Turn the Demon": {
        "name": "Hóa Giải Tâm Ma",
        "summary": "Trực diện chiến đấu với tâm ma trong gương để gột 30 tâm ma và nhận cộng thêm Chuyển Ma vĩnh viễn (tối đa 10).",
    },
    "Know Your Demon": {
        "name": "Thức Ma",
        "summary": "Hiển thị chính xác số tâm ma hiện tại và các ngưỡng thử thách sắp tới.",
    },
    "Demon's Lesson": {
        "name": "Ma Kiếp Thành Đạo",
        "summary": "Mỗi lần Chuyển Ma ban +2% ngộ tính.",
    },
    "Dao Heart": {
        "name": "Đạo Tâm",
        "summary": "Đạo tâm của ngươi củng cố kiểm tra tâm ma khi đột phá và cộng +15 kháng hồn trong chiến đấu.",
    },
    "Steady Heart": {
        "name": "Định Tâm",
        "summary": "Không một sự kiện đơn lẻ nào có thể tăng tâm ma của ngươi quá 10.",
    },
    "Heart Ward": {
        "name": "Tâm Thuẫn",
        "summary": "Khi đạo tâm vững vàng, hiệu ứng Mê Hoặc bị khước từ.",
    },
    "Question the Heart": {
        "name": "Vấn Tâm",
        "summary": "Mỗi mùa một lần khi bế quan, soi xét lựa chọn đã qua để nhận phúc lợi ngộ tính, tốc độ hoặc đột phá theo mùa.",
    },
    "Clear Doubts": {
        "name": "Giải Nghi",
        "summary": "Nhận +5% ngộ tính khi tâm ma của ngươi duy trì dưới 20.",
    },
    "Right Question": {
        "name": "Chánh Vấn",
        "summary": "Vấn Tâm mở khóa câu trả lời giác ngộ thứ tư.",
    },
    "Resolve": {
        "name": "Kiên Định",
        "summary": "Trên 50% sinh lực nhận +15 kháng trạng thái và thanh tẩy ổn định; dưới 50% sinh lực nhận +25 kháng trạng thái.",
    },
    "Unwavering": {
        "name": "Bất Di",
        "summary": "Phản lại và khước từ lời nguyền đầu tiên nhắm vào ngươi mỗi trận.",
    },
    "Resolve Rewarded": {
        "name": "Đạo Tâm Thành Tựu",
        "summary": "Thắng trận khi đang mang từ 3 lời nguyền trở lên ban +1 đạo tâm vĩnh viễn.",
    },
    "Sudden Clarity": {
        "name": "Đốn Ngộ",
        "summary": "Thắng địch cảnh giới cao hơn hoặc dưới 20% sinh lực ban Thanh Minh (+15% tiến độ bế quan kế tiếp).",
    },
    "Clear Morning": {
        "name": "Thanh Thần",
        "summary": "Tiến độ bế quan nhận thêm +5% trong mùa ngay sau khi có Thanh Minh.",
    },
    "Clear in Battle": {
        "name": "Tâm Tịnh Lâm Trận",
        "summary": "Khi tâm ma dưới 20, nhận +5 pp chính xác.",
    },
    "No Demon Left Inside": {
        "name": "Nội Vô Tâm Ma",
        "summary": "Hóa Giải Tâm Ma áp dụng cho mọi thử thách tâm ma và Chuyển Ma tối đa là 20 (+20 kháng hồn). Đánh đổi: Ngươi không bao giờ có thể mượn sức mạnh chiến đấu từ tâm ma.",
    },
    "Heart Like a Mirror": {
        "name": "Tâm Như Minh Kính",
        "summary": "Cộng thêm đột phá của Đạo Tâm tăng lên +8 pp và ban +15% suy giảm sát thương trước hồn kích. Đánh đổi: Tâm ma nhận từ thất bại tăng gấp đôi.",
    },
    "Ask and Be Answered": {
        "name": "Hữu Vấn Tất Đáp",
        "summary": "Vấn Tâm kích hoạt mỗi tháng một lần thay vì mỗi mùa. Đánh đổi: Thời gian bế quan mỗi mùa giảm 20%.",
    },

    # --- 11. thai_duong ---
    "Sunrise": {
        "name": "Nhật Xuất",
        "summary": "Trong 8 giây đầu, đòn Hỏa của ngươi gây L5 +35 và gây thêm 3 tầng Thiêu Đốt trong 6 nhịp.",
    },
    "Crow Takes Wing": {
        "name": "Kim Ô Khởi Dực",
        "summary": "Nhận +40% tốc độ mở màn đầu trận để hỏa pháp đầu tiên giáng xuống thật nhanh.",
    },
    "Early Warmth": {
        "name": "Sơ Dương",
        "summary": "Mở màn mỗi trận với 10 tầng tăng ích Hỏa trong 8 nhịp.",
    },
    "High Noon": {
        "name": "Chính Ngọ",
        "summary": "Từ giây 15 đến giây 25, đòn đánh của ngươi gây L5 +50 và không thể bị né tránh.",
    },
    "Long Noon": {
        "name": "Trường Ngọ",
        "summary": "Đỉnh điểm của Chính Ngọ kéo dài sang 25-28 giây với L5 +35.",
    },
    "Sunstroke": {
        "name": "Nhật Chước",
        "summary": "Trong thời gian Chính Ngọ (15-28 giây), đòn chí mạng của ngươi gây Lộ Sơ Hở.",
    },
    "Scorching Sun": {
        "name": "Liệt Nhật",
        "summary": "Đòn Hỏa gây Lộ Sơ Hở (mỗi 3 giây một lần), còn đòn Quang nhóm 4 tầng Thiêu Đốt trong 6 nhịp.",
    },
    "Sun-Bleached": {
        "name": "Nhật Bạc",
        "summary": "Trước địch đang Lộ Sơ Hở, đòn Hỏa của ngươi xuyên +20 kháng Hỏa.",
    },
    "Light Feeds Fire": {
        "name": "Quang Dưỡng Hỏa",
        "summary": "Mỗi đòn Quang ban 1 tầng tăng ích Hỏa trong 6 nhịp.",
    },
    "Corona": {
        "name": "Nhật Vựng",
        "summary": "Khi giữ từ 20 tầng tăng ích Hỏa trở lên, mỗi nhịp tỏa tầng Thiêu Đốt lên địch (1 tầng mỗi 10 tăng ích Hỏa, 4 nhịp).",
    },
    "Heat Haze": {
        "name": "Nhiệt Khí Mờ Mịt",
        "summary": "Khi giữ từ 20 tầng tăng ích Hỏa trở lên, đòn Hỏa gây 2 tầng Thổ giảm chính xác trong 3 nhịp.",
    },
    "Radiant Body": {
        "name": "Dương Thân",
        "summary": "Mỗi 2 tầng tăng ích Hỏa ngươi giữ ban +1 kháng Hỏa.",
    },
    "Last Blaze": {
        "name": "Hồi Quang Phản Chiếu",
        "summary": "Khi dưới 30% sinh lực, đòn Hỏa và Quang nhận L5 +45 và tăng ích Hỏa bùng lên.",
    },
    "Setting Sun": {
        "name": "Tịch Dương",
        "summary": "Mỗi trận một lần khi rơi xuống dưới 30% sinh lực, nhận 20 tầng tăng ích Hỏa trong 10 nhịp.",
    },
    "Afterglow": {
        "name": "Dư Huy",
        "summary": "Mỗi trận một lần sau khi trụ 5 giây dưới 30% sinh lực, hồi phục 10% sinh lực tối đa.",
    },
    "A Sun That Never Sets": {
        "name": "Vĩnh Nhật Bất Lạc",
        "summary": "Chính Ngọ trải rộng từ 10-30 giây với L5 +50 và đòn không thể né. Đánh đổi: Trước giây 10 đòn đánh giảm 30% sát thương (L2 -30).",
    },
    "Golden Crow": {
        "name": "Kim Ô",
        "summary": "Nhật Vựng kích hoạt chỉ từ 10 tầng tăng ích Hỏa và tỏa gấp đôi tầng Thiêu Đốt mỗi nhịp. Đánh đổi: Đòn Hỏa trực tiếp giảm 20% sát thương (L2 -20).",
    },
    "Ten Suns": {
        "name": "Thập Nhật",
        "summary": "Lộ Sơ Hở từ Liệt Nhật kéo dài 2 nhịp và đòn Quang gây gấp đôi tầng Thiêu Đốt. Đánh đổi: Sinh lực tối đa giảm 20%.",
    },
    "Twilight Sovereign": {
        "name": "Hoàng Hôn Chi Chủ",
        "summary": "Hồi Quang Phản Chiếu kích hoạt sớm ở mức 50% sinh lực thay vì 30%. Đánh đổi: Ngươi không thể hồi máu vượt quá 60% sinh lực.",
    },

    # --- 12. the_oath ---
    "Oath to Heaven": {
        "name": "Thệ Thiên",
        "summary": "Lập tối đa 3 lời thề trọn đời; mỗi lời thề giữ vững ban sát thương vĩnh viễn (+10 L5) và định lực.",
    },
    "Witnessed Oath": {
        "name": "Thiên Chứng",
        "summary": "Lời thề giữ vững đầu tiên mang lại gia trì chiến đấu mạnh hơn +50% (+5 L5).",
    },
    "Oath Strength": {
        "name": "Thệ Lực",
        "summary": "Nhận +10 kháng trạng thái khi các lời thề của ngươi chưa bị phá.",
    },
    "Heaven-Bound Contract": {
        "name": "Thiên Ước",
        "summary": "Khế ước với NPC được thiên đạo giám sát: kẻ bội ước chịu lời nguyền suốt một năm còn ngươi nhận cơ duyên.",
    },
    "Good Terms": {
        "name": "Điều Khoản Hậu",
        "summary": "Phần thưởng nhiệm vụ từ khế ước chính thức tăng +15%.",
    },
    "Read the Fine Print": {
        "name": "Soi Từng Chữ",
        "summary": "Phơi bày chi phí ẩn và điều kiện ràng buộc trong các lời mời sự kiện.",
    },
    "Heaven Witnesses": {
        "name": "Thiên Địa Giám Chứng",
        "summary": "Kẻ địch từng phá thề hoặc bội ước chịu +20% sát thương từ đòn đánh của ngươi.",
    },
    "Clear Record": {
        "name": "Thanh Bạch",
        "summary": "Khi ngươi chưa từng phá thề, tâm ma sinh ra giảm 15%.",
    },
    "Perjurer's Bane": {
        "name": "Khắc Tinh Kẻ Bội Thề",
        "summary": "Lời nguyền ngươi đặt lên kẻ bội thề kháng lại việc bị thanh tẩy (curse_fast).",
    },
    "Sworn Siblings": {
        "name": "Kết Nghĩa Kim Lan",
        "summary": "Kết nghĩa với tối đa 3 NPC, họ sẽ hỗ trợ ngươi vật phẩm, tin tức và giải cứu trong các sự kiện thế giới.",
    },
    "Sibling's Gift": {
        "name": "Lễ Nghĩa Kết Bái",
        "summary": "Mỗi huynh đệ kết nghĩa gửi tặng một món quà hằng năm.",
    },
    "Avenge": {
        "name": "Báo Thù",
        "summary": "Trước kẻ sát hại huynh đệ kết nghĩa, gây +25% sát thương.",
    },
    "Call In a Debt": {
        "name": "Đòi Ân Tình",
        "summary": "Đòi ân nghĩa từ những NPC ngươi từng cứu hoặc tha mạng để lấy vật phẩm, bản sao công pháp hoặc nơi trú ẩn an toàn.",
    },
    "Spared Foe": {
        "name": "Tha Mạng",
        "summary": "Tha cho NPC bại trận ràng buộc họ vào một món nợ ân tình.",
    },
    "Interest": {
        "name": "Lãi Ân Tình",
        "summary": "Món nợ chưa đòi quá 5 năm trả gấp đôi khi ngươi đến đòi.",
    },
    "A Word Is Law": {
        "name": "Nhất Ngôn Vi Pháp",
        "summary": "Lập tối đa 5 lời thề trọn đời để nhận uy quyền chiến đấu vĩnh viễn L2 +16. Đánh đổi: Phá bất kỳ lời thề nào mất thêm 10 năm thọ nguyên ngoài hình phạt thông thường.",
    },
    "Heaven Is My Witness": {
        "name": "Hoàng Thiên Hậu Thổ",
        "summary": "Cơn giận của Thiên Địa Giám Chứng nhân đôi (+20 L5 trước kẻ bất nghĩa hoặc mang lời nguyền). Đánh đổi: Ngươi không bao giờ được chọn phương án lừa lọc trong khế ước sự kiện.",
    },

    # --- 13. ti ---
    "The Red Thread": {
        "name": "Hồng Tuyến",
        "summary": "Buộc sợi chỉ đỏ nhân duyên vào một NPC mỗi năm một lần để bảo đảm cơ duyên và đọc được vận mệnh của họ.",
    },
    "Lucky Knot": {
        "name": "Kết Duyên Lành",
        "summary": "Cơ duyên thông qua NPC mang Hồng Tuyến ban thêm một lượt quay phần thưởng.",
    },
    "Thread of Return": {
        "name": "Sợi Chỉ Hồi Quy",
        "summary": "Mỗi mùa một lần, lần theo sợi tơ của ngươi để trở về thẳng động phủ.",
    },
    "Bind": {
        "name": "Trói Buộc",
        "summary": "Đòn đánh của ngươi bủa vây địch bằng Trói Buộc và Trì Hoãn, khóa đường thoát và làm chậm nhịp địch.",
    },
    "Snag": {
        "name": "Vướng Tơ",
        "summary": "Đòn đánh đầu tiên mỗi trận lập tức gây Trói Buộc và 2 tầng Trì Hoãn.",
    },
    "Tighten": {
        "name": "Siết Chặt",
        "summary": "Địch đang bị Trói Buộc hoặc chậm nặng chịu L5 +12 từ đòn Vật Lý của ngươi.",
    },
    "Webs": {
        "name": "Thiên La Địa Võng",
        "summary": "Giăng sẵn 3 Mạng Nhện bật nổ khi bị đánh trúng (3 lượt), tung đòn kích phát Vật Lý và trói địch.",
    },
    "Quick Web": {
        "name": "Tốc Võng",
        "summary": "Giăng thêm +1 Mạng Nhện đầu trận ngay cả khi rơi vào trận bất ngờ.",
    },
    "Web Remembers": {
        "name": "Tơ Tự Dệt Lại",
        "summary": "Sau 10 giây, một Mạng Nhện đã bật nổ sẽ tự dệt lại một lần.",
    },
    "Strings Attached": {
        "name": "Liên Ty Khống Nhịp",
        "summary": "Buộc một sợi tơ vào nhịp của địch: khi bị đánh trúng (mỗi 3 giây một lần), sợi tơ bật ngược đánh trả một đòn Vật Lý miễn phí (hệ số 0.5).",
    },
    "Jerk the String": {
        "name": "Giật Tơ",
        "summary": "Sau khi Liên Ty Khống Nhịp kích hoạt, đòn đánh của ngươi gây L5 +10 trong 2 giây.",
    },
    "Cut Strings": {
        "name": "Đoạn Ty Bất Tuyệt",
        "summary": "Miễn nhiễm Câm Lặng của địch cắt đứt sợi tơ đang buộc của ngươi.",
    },
    "Seamless Robe": {
        "name": "Thiên Y Vô Phùng",
        "summary": "Mỗi khi Mạng Nhện hoặc Sợi Tơ bật nổ (mỗi 3 giây một lần), dệt lại 3% sinh lực tối đa vào hộ thuẫn thân thể.",
    },
    "Silk Lining": {
        "name": "Lót Tơ",
        "summary": "Khi còn Mạng Nhện chưa kích hoạt, hộ thuẫn thân thể của ngươi bền hơn +15%.",
    },
    "Thread Snare": {
        "name": "Bẫy Tơ",
        "summary": "Khi hộ thuẫn thân thể vỡ, trói kẻ tấn công bằng Trói Buộc và 3 tầng Trì Hoãn.",
    },
    "Every Thread Leads to You": {
        "name": "Vạn Tuyến Quy Nhất",
        "summary": "Dệt 6 Mạng Nhện thay vì 3 lúc đầu trận để bủa vây liên hoàn. Đánh đổi: Chiêu thức của ngươi giảm 25% sát thương (L2 -25).",
    },
    "The Spider Queen": {
        "name": "Thiên Ty Chi Chủ",
        "summary": "Trói Buộc gây gấp đôi tầng Trì Hoãn và tước né tránh của địch (-10 pp né tránh). Đánh đổi: Lời nguyền của ngươi ngắn hơn một nửa (-50% thời lượng trạng thái).",
    },
    "Master of Strings": {
        "name": "Bậc Thầy Khống Ty",
        "summary": "Liên Ty Khống Nhịp tăng gấp đôi tần suất bật trả (mỗi 1.5 giây) với hai sợi tơ buộc sẵn. Đánh đổi: Ngươi không thể lắp quá 3 chiêu thức.",
    },

    # --- 14. tinh_cam ---
    "Joy": {
        "name": "Hỷ",
        "summary": "Mỗi lần chí mạng hoặc hồi từ 3% sinh lực trở lên đưa ngươi vào trạng thái Hỷ trong 4 giây: +20% tốc độ chiêu thức và +15% hồi máu.",
    },
    "Good Spirits": {
        "name": "Hoan Hỷ",
        "summary": "Mở màn mọi trận đấu trong tâm trạng Hỷ sẵn sàng suốt 4 giây.",
    },
    "Shared Joy": {
        "name": "Đồng Hỷ",
        "summary": "Khi đang ở trạng thái Hỷ, đồng hành của ngươi tấn công nhanh hơn 15%.",
    },
    "Anger": {
        "name": "Nộ",
        "summary": "Mỗi đòn nặng phải chịu tích 1 tầng Nộ (tối đa 15), ban L5 +3 mỗi tầng Nộ.",
    },
    "Quick Temper": {
        "name": "Nổi Giận Nhanh",
        "summary": "Đòn đánh đầu tiên ngươi chịu mỗi trận lập tức ban 3 tầng Nộ.",
    },
    "Cold Fury": {
        "name": "Lãnh Nộ",
        "summary": "Khi có từ 10 tầng Nộ trở lên, cơn giận giữ vững và ban +10% sát thương chí mạng.",
    },
    "Sorrow": {
        "name": "Ai",
        "summary": "Chịu đòn nặng đưa ngươi vào trạng thái Ai trong 6 giây: gây Suy Tàn một lần và kéo dài lời nguyền +25%.",
    },
    "Weep": {
        "name": "Khấp",
        "summary": "Khi bước vào trạng thái Ai, thanh tẩy 3 tầng bất lợi trên bản thân.",
    },
    "Shared Grief": {
        "name": "Đồng Ai",
        "summary": "Khi đang ở trạng thái Ai, đòn Hàn của ngươi gây 2 tầng Băng trong 6 nhịp.",
    },
    "Love": {
        "name": "Ái",
        "summary": "Đòn đánh của đồng hành mạnh dần theo sinh lực đã mất của ngươi (+1% mỗi 5% đã mất, tối đa +20%) và hồi cho ngươi 0.5% sinh lực tối đa.",
    },
    "Together": {
        "name": "Đồng Tâm",
        "summary": "Đồng hành của ngươi khai chiến mau lẹ (+15% tốc độ đồng hành).",
    },
    "Protective": {
        "name": "Hộ Mệnh",
        "summary": "Khi đang ở trạng thái Ái, đòn đánh nhắm vào ngươi bị suy giảm 8%.",
    },
    "Fear": {
        "name": "Cụ",
        "summary": "Đòn chí mạng của ngươi làm địch chùn bước, đẩy lùi đồng hồ chiêu thức kế tiếp 0.5 giây và gây Trì Hoãn.",
    },
    "Nervous Foe": {
        "name": "Địch Tâm Bất An",
        "summary": "Đầu trận, đẩy lùi đồng hồ chiêu thức đầu tiên của địch thêm 0.5 giây.",
    },
    "Smell of Fear": {
        "name": "Ngửi Mùi Sợ Hãi",
        "summary": "Đòn đánh lên địch đang hoảng sợ hoặc bị làm chậm gây L5 +12.",
    },
    "Every Feeling, Mastered": {
        "name": "Thất Tình Viên Mãn",
        "summary": "Duy trì Hỷ, Nộ, Ai và Ái đồng thời ở mức cộng hưởng hài hòa 40% (+8% tốc độ, +12 L5, +8% hồi máu). Đánh đổi: Không tâm trạng đơn lẻ nào đạt được đỉnh tối đa.",
    },
    "Burning Anger": {
        "name": "Phần Nộ",
        "summary": "Giới hạn Nộ tăng lên 25 và không bao giờ suy giảm khi đã tích. Đánh đổi: Ngươi không bao giờ vào được Hỷ hay Ái, và lượng hồi máu bị giảm một nửa (-50% hồi máu).",
    },
    "Love Unto Death": {
        "name": "Ái Chí Tử",
        "summary": "Cộng thêm sức mạnh đồng hành của Ái tăng gấp đôi (+1% mỗi 2% sinh lực đã mất, tối đa +40%). Đánh đổi: Ngươi không thể tự hồi máu bằng công pháp hồi phục (-100% hồi máu từ chiêu thức).",
    },

    # --- 15. vo_tinh ---
    "Cut All Ties": {
        "name": "Tuyệt Tình",
        "summary": "Không sinh tâm ma trong chiến đấu; hiệu ứng Mê Hoặc, Hoảng Sợ và đọc tâm trạng vô hiệu với ngươi.",
    },
    "No Regrets": {
        "name": "Vô Hối",
        "summary": "Tâm ma nhận từ các sự kiện thế giới phai nhanh gấp đôi.",
    },
    "Unmoved by Pleas": {
        "name": "Tâm Bất Động",
        "summary": "Hiệu ứng Mê Hoặc nhắm vào ngươi luôn bị khước từ.",
    },
    "Steady Power": {
        "name": "Hằng Lực",
        "summary": "Thay thế dao động thất thường bằng cộng thêm cố định L5 +15 luôn hiệu lực từ đầu đến cuối trận.",
    },
    "Measured": {
        "name": "Chuẩn Mực",
        "summary": "Đòn đánh của ngươi luôn chuẩn xác (+5 pp chính xác và +3 pp tỷ lệ chí mạng).",
    },
    "No Peaks": {
        "name": "Bình Lặng",
        "summary": "Làm cùn các đợt bùng nổ và kết liễu của địch (+10% suy giảm sát thương khi bị thương).",
    },
    "Forget Feeling, Find the Way": {
        "name": "Vong Tình Ngộ Đạo",
        "summary": "Sự dứt bỏ làm sắc bén nghiên cứu: nhận +1% ngộ tính mỗi 10 tâm ma dưới 50 (tối đa +5%).",
    },
    "Distant": {
        "name": "Đạm Bạc",
        "summary": "Bế quan bị gián đoạn chỉ mất một nửa tiến độ tu luyện.",
    },
    "Above It All": {
        "name": "Siêu Thoát",
        "summary": "Nhận +1 pp khi kiểm tra tâm ma lúc đột phá.",
    },
    "Heartless Strength": {
        "name": "Vô Tình Chi Lực",
        "summary": "Khi không mang đồng hành, gây L5 +15 và nhận +10% x_soul.",
    },
    "Travel Light": {
        "name": "Độc Bộ Khinh Hành",
        "summary": "Khi không mang đồng hành, di chuyển nhanh hơn 10% trên khắp đại lục.",
    },
    "No One to Lose": {
        "name": "Vô Khả Thất",
        "summary": "Khi không mang đồng hành, tâm ma từ sự kiện mất mát bằng 0.",
    },
    "Heart of Stone": {
        "name": "Tâm Thạch",
        "summary": "Miễn nhiễm Câm Lặng và giảm một nửa gánh nặng lời nguyền (+30 kháng trạng thái).",
    },
    "Unblinking": {
        "name": "Bất Chớp",
        "summary": "Phớt lờ hiệu ứng bào mòn giáp từ Lộ Sơ Hở (+35 kháng khi đang Lộ Sơ Hở).",
    },
    "Unshaken": {
        "name": "Bất Dao Động",
        "summary": "Đẩy lùi đồng hồ chiêu thức nhắm vào ngươi bị giảm một nửa (+50 kháng đẩy lùi).",
    },
    "Heaven Has No Heart": {
        "name": "Thiên Địa Bất Nhân",
        "summary": "Cộng thêm cố định của Hằng Lực tăng lên L5 +25. Đánh đổi: Các hiệu ứng L5 có điều kiện từ Đạo khác trở nên vô hiệu.",
    },
    "The Highest Forget Feeling": {
        "name": "Thái Thượng Vong Tình",
        "summary": "Lời nguyền trên ngươi bị cắt ngắn (+50 kháng trạng thái và miễn nhiễm Mê Hoặc/Câm Lặng). Đánh đổi: Ngươi không thể kết duyên hay lập ràng buộc (đạo lữ, kết nghĩa, đệ tử hoặc đồng hành).",
    },
    "Stone Heart, Iron Hand": {
        "name": "Thiết Thạch Tâm Trường",
        "summary": "Tâm Thạch ban miễn nhiễm các lời nguyền biến đổi quy tắc (Câm Lặng, Phong Mạch, Trì Hoãn, Trói Buộc). Đánh đổi: Lượng hồi máu của ngươi giảm một nửa (-50% lượng hồi nhận).",
    },

    # --- 16. vuc ---
    "Unfold the Domain": {
        "name": "Triển Khai Đạo Vực",
        "summary": "Ở giây thứ 10 triển khai Đạo Vực trong 12 giây (tốn 20% linh lực): nhận L4 +20 khi đứng bên trong.",
    },
    "Quick Unfolding": {
        "name": "Tốc Triển",
        "summary": "Đạo Vực mở ra sớm hơn (từ giây thứ 7 trở đi, thêm L4 +10 sớm).",
    },
    "Lingering Domain": {
        "name": "Dư Vực",
        "summary": "Đạo Vực duy trì lâu hơn 3 giây (kéo dài L4 +15 tới giây 25).",
    },
    "Domain Rules": {
        "name": "Vực Tắc",
        "summary": "Khi Đạo Vực đang mở (10-22 giây), áp đặt Minh Địa (Lộ Sơ Hở) và Trọng Khí (đẩy lùi đồng hồ 0.5 giây).",
    },
    "Third Rule": {
        "name": "Đệ Tam Tắc",
        "summary": "Áp đặt quy tắc thứ ba trong Đạo Vực: đòn đánh của ngươi không thể bị né tránh.",
    },
    "Rule Echo": {
        "name": "Dư Âm Vực Tắc",
        "summary": "Vực Tắc vọng lại 2 giây sau khi thu vực (gây Lộ Sơ Hở ở giây 22).",
    },
    "Domain Pressure": {
        "name": "Vực Áp",
        "summary": "Mỗi nhịp địch đứng trong Đạo Vực (10-22 giây), gây 1 tầng Trì Hoãn và 1 tầng Phá Giáp.",
    },
    "Pressure Point": {
        "name": "Áp Huyệt",
        "summary": "Nhịp mở màn của Đạo Vực gây Phong Mạch lên địch.",
    },
    "No Room to Breathe": {
        "name": "Ngạt Thở",
        "summary": "Bên trong Đạo Vực, bóp nghẹt hồi phục của địch bằng Trệ Khí.",
    },
    "Sanctuary": {
        "name": "Tịnh Vực",
        "summary": "Bên trong Đạo Vực (10-22 giây), sát thương phải chịu giảm 20% và hồi phục cả hai nguồn tăng gấp đôi.",
    },
    "Safe Unfolding": {
        "name": "An Triển",
        "summary": "Khi triển khai Đạo Vực ở giây thứ 10, thanh tẩy 5 tầng bất lợi.",
    },
    "Domain Shield": {
        "name": "Vực Thuẫn",
        "summary": "Khi Đạo Vực khép lại ở giây 22, khôi phục hộ thuẫn thân thể bằng 4% sinh lực tối đa.",
    },
    "Domain Lord": {
        "name": "Vực Chủ",
        "summary": "Đạo Vực của ngươi được tính là địa lợi bản mệnh ngay cả trong trận bất ngờ (+12 L4 bên trong Đạo Vực).",
    },
    "Carry the Ground": {
        "name": "Tùy Thân Địa Lợi",
        "summary": "Trong trận bất ngờ, triển khai sớm ở giây thứ 6 với +8 L4.",
    },
    "Ground Memory": {
        "name": "Địa Mạch Ký Ức",
        "summary": "Trận pháp đã bày trong mùa này tiếp thêm +8 L4 uy lực bên trong Đạo Vực.",
    },
    "Within My Domain, I Decide": {
        "name": "Vực Trung Ngã Định",
        "summary": "Triển khai Đạo Vực hai lần mỗi trận (10-22 giây và 28-40 giây) với L4 +25 và trọn bộ Vực Tắc. Đánh đổi: Ngoài Đạo Vực, đòn đánh của ngươi giảm 25% sát thương (L2 -25).",
    },
    "Endless Domain": {
        "name": "Vô Tận Đạo Vực",
        "summary": "Một khi đã mở ở giây 15, Đạo Vực không bao giờ khép lại trong phần còn lại của trận (L4 +25 vĩnh viễn). Đánh đổi: Tốn 40% linh lực tối đa để mở và không thể mở trước giây 15.",
    },
    "Domain of Crushing Heaven": {
        "name": "Áp Thiên Đạo Vực",
        "summary": "Vực Áp nhân đôi lượng lời nguyền gây ra (2 Trì Hoãn và 2 Phá Giáp mỗi nhịp). Đánh đổi: Ngươi không thể né tránh hay thoát thân khi đang đứng trong Đạo Vực.",
    },
}

L10N_EN_EFFECTS: dict[str, dict[str, str]] = {
    # --- 1. bi_ngan ---
    "Flower without Leaves": {
        "name": "Flower without Leaves",
        "summary": "Your Fire and Chaos hits adapt toward the foe's weaker defence, converting pressure across both types.",
    },
    "Lily Root": {
        "name": "Lily Root",
        "summary": "Your Chaos hits apply 2 Burn stacks for 6 pulses and your Fire hits apply 2 Poison stacks for 6 pulses.",
    },
    "Blooming in Autumn": {
        "name": "Blooming in Autumn",
        "summary": "After 30 s of fight, your Fire and Chaos hits deal L5 +12.",
    },
    "To the Other Shore": {
        "name": "To the Other Shore",
        "summary": "Once per fight at 15% health, your escape channel fires automatically with +30 pp escape chance.",
    },
    "Ferryman's Fee": {
        "name": "Ferryman's Fee",
        "summary": "A failed escape restores 10% of max health.",
    },
    "Mist on the River": {
        "name": "Mist on the River",
        "summary": "Pursuers cannot push your escape chance down; gain +12 pp escape chance.",
    },
    "Forget": {
        "name": "Forget",
        "summary": "Every 9 s, Silence the foe's most-slotted art form for 2 pulses.",
    },
    "Lost Thread": {
        "name": "Lost Thread",
        "summary": "Your soul hits delay the foe's next art timer by 0.3 s (with falloff).",
    },
    "Meng's Soup": {
        "name": "Meng's Soup",
        "summary": "The first curse you place each fight lasts 2 pulses longer.",
    },
    "Enlightened at the Edge": {
        "name": "Enlightened at the Edge",
        "summary": "Each fight won after falling below 15% health grants comprehension progress and removes 5 heart demon.",
    },
    "Unafraid": {
        "name": "Unafraid",
        "summary": "Below 30% health, Silence and fear curses on you end sooner (+20 status resistance).",
    },
    "See the Shore": {
        "name": "See the Shore",
        "summary": "Breakthrough chance +1 pp after winning a fight below 15% health.",
    },
    "Red Petals": {
        "name": "Red Petals",
        "summary": "Each 10% max health lost grows 1 Petal; at Down each Petal bursts as Fire damage to the foe.",
    },
    "Petal Shield": {
        "name": "Petal Shield",
        "summary": "Each grown Petal grants a body shield of 2% max health.",
    },
    "Early Bloom": {
        "name": "Early Bloom",
        "summary": "Once per fight at 5 Petals, release 2 Petals immediately as a Fire burst.",
    },
    "Death and Awakening, One Shore": {
        "name": "Death and Awakening, One Shore",
        "summary": "Red Petals burst at a Down refusal instead of the last act and save you once. Closes: Your health regeneration is dampened by 100 (halved).",
    },
    "The Far-Shore Flower Blooms": {
        "name": "The Far-Shore Flower Blooms",
        "summary": "Red Petals grow twice as fast (per 5% max health lost) and hit harder. Closes: Your max health is 30% lower.",
    },
    "River without Return": {
        "name": "River without Return",
        "summary": "Forget fires every 6 s instead of every 9 s. Closes: You apply no curse other than Forget's Silence.",
    },
    "The Other Shore": {
        "name": "The Other Shore",
        "summary": "To the Other Shore always succeeds when triggered. Closes: Fights you flee count as defeats for heart demon, doubled.",
    },

    # --- 2. chuong ---
    "One Palm Fells a Mountain": {
        "name": "One Palm Fells a Mountain",
        "summary": "Your Force palm hits ignore block and push the foe's next art timer back 0.5 s (once per 3 s).",
    },
    "Weighty": {
        "name": "Weighty",
        "summary": "Your slow palm arts deal L5 +12.",
    },
    "Shockwave": {
        "name": "Shockwave",
        "summary": "When your palm hit breaks a ward shield, apply 1 Qi Disruption stack.",
    },
    "Palm Wind": {
        "name": "Palm Wind",
        "summary": "Each palm art hit grants 1 Wind buff stack for 4 pulses; at 10+ Wind buffs, palm hits also apply 2 Wind debuff stacks.",
    },
    "Wind Pressure": {
        "name": "Wind Pressure",
        "summary": "Your palm hits pierce through enemy evade (+8 accuracy on palm hits).",
    },
    "Light Palm": {
        "name": "Light Palm",
        "summary": "Your quick palm arts cost 20% less linh lực while you hold 5+ Wind buff stacks.",
    },
    "Internal Injury": {
        "name": "Internal Injury",
        "summary": "Your palm hits lodge Internal Injury past shields, bursting every 3 s as unblocked Force damage.",
    },
    "Shaken Meridians": {
        "name": "Shaken Meridians",
        "summary": "When Internal Injury bursts, apply 2 Stagnation stacks to the target.",
    },
    "Deep Palm": {
        "name": "Deep Palm",
        "summary": "Your palm hits on a foe bearing Internal Injury penetrate +10 Force resistance.",
    },
    "Burning Palm": {
        "name": "Burning Palm",
        "summary": "Your palm hits apply 3 Burn stacks for 6 pulses and gain +1% palm art speed per 5 Burn stacks on the foe (cap +30%).",
    },
    "Hot Palm Hands": {
        "name": "Hot Palm Hands",
        "summary": "Your palm crits apply 5 extra Burn stacks for 6 pulses.",
    },
    "Branded": {
        "name": "Branded",
        "summary": "A target bearing 30+ Burn stacks takes L5 +12 from your palm hits.",
    },
    "A Thousand Hands": {
        "name": "A Thousand Hands",
        "summary": "Every 5th palm hit lands an extra Force palm trigger strike (c_trig 0.6).",
    },
    "Rhythm of Palms": {
        "name": "Rhythm of Palms",
        "summary": "Consecutive palm hits within 2 s build momentum: L5 +2 per stack (cap +20).",
    },
    "Open Hand": {
        "name": "Open Hand",
        "summary": "Your basic attack strikes as a palm blow (+15% basic damage and speed).",
    },
    "One Palm, a Mountain Falls": {
        "name": "One Palm, a Mountain Falls",
        "summary": "Internal Injury bursts every 2 s for double stored Force damage past shields. Closes: Your palm hits deal 30% less direct damage (L2 -30).",
    },
    "Thousand-Hand Body": {
        "name": "Thousand-Hand Body",
        "summary": "You may slot 2 extra quick palm arts and gain +25% quick palm speed. Closes: Your slow arts cannot be slotted and your basic attack deals 50% less.",
    },
    "Palm of the Furnace": {
        "name": "Palm of the Furnace",
        "summary": "Hitting with a palm every 3 s freezes Burn batch timers on the target (cap 60). Closes: Your non-palm Fire hits deal 30% less (L2 -30).",
    },
    "Empty Hand": {
        "name": "Empty Hand",
        "summary": "Your palm hits deal L5 +15 per empty art slot (modeled at +30 L5 barehanded). Closes: You cannot equip a weapon artifact.",
    },

    # --- 3. co ---
    "Walk Alone": {
        "name": "Walk Alone",
        "summary": "With no companion attached, your hits deal L5 +15.",
    },
    "Lone Wolf": {
        "name": "Lone Wolf",
        "summary": "With no companion attached, gain +10% art speed.",
    },
    "No One to Save": {
        "name": "No One to Save",
        "summary": "With no companion attached, at low health unleash a final retaliation strike.",
    },
    "Rogue Cultivator": {
        "name": "Rogue Cultivator",
        "summary": "With no sect, technique learning is 20% faster and your hits deal +10% damage.",
    },
    "Nobody's Disciple": {
        "name": "Nobody's Disciple",
        "summary": "With no sect, market prices are never raised by sect enmities.",
    },
    "Wanderer's Luck": {
        "name": "Wanderer's Luck",
        "summary": "With no sect, gain +10% fortunate encounters on the road.",
    },
    "The Lone Star": {
        "name": "The Lone Star",
        "summary": "Seasons spent without companion or sect build Loneliness (cap 40): +0.5% crit damage and +0.1 pp crit chance each.",
    },
    "Solitary Season": {
        "name": "Solitary Season",
        "summary": "Loneliness accumulates twice as fast during seasons of seclusion.",
    },
    "Ill-Starred": {
        "name": "Ill-Starred",
        "summary": "Your crits deal +15% crit damage against foes backed by allies or companions.",
    },
    "The Lone Blade": {
        "name": "The Lone Blade",
        "summary": "With exactly one weapon artifact equipped, double its artifact attack bonus (+20 L1).",
    },
    "Light Pack": {
        "name": "Light Pack",
        "summary": "With one artifact equipped, unused thần thức bolsters your soul resistance (+10 soul res).",
    },
    "Blade Remembers": {
        "name": "Blade Remembers",
        "summary": "Your lone weapon gains +1% attack per defeated cultivator (cap +20%).",
    },
    "Cold Heart": {
        "name": "Cold Heart",
        "summary": "Immune to grief and loss heart demon; fear and charm effects fail against you.",
    },
    "Indifference": {
        "name": "Indifference",
        "summary": "Charmed effects on you are refused.",
    },
    "Frost Gaze": {
        "name": "Frost Gaze",
        "summary": "The foe's opening burst is blunted (-15% damage taken for the first 3 s).",
    },
    "Alone under Heaven": {
        "name": "Alone under Heaven",
        "summary": "Walk Alone rises to L5 +35 and grants +10% max health. Closes: You can never attach a companion or join a sect.",
    },
    "Lone Star of Calamity": {
        "name": "Lone Star of Calamity",
        "summary": "Loneliness has no cap, granting enduring crit mastery. Closes: Friendly NPC fortune encounters are halved.",
    },
    "Blade and Shadow": {
        "name": "Blade and Shadow",
        "summary": "The Lone Blade's attack bonus rises to +200% (+40 L1). Closes: You can equip only one artifact of any role (no armour).",
    },

    # --- 4. hoa_lac ---
    "Falling with Intent": {
        "name": "Falling with Intent",
        "summary": "For the first 20 s, your crits scatter 3 Petal trigger hits (c_trig 0.15 each).",
    },
    "First Petal": {
        "name": "First Petal",
        "summary": "Your first art hit each fight crits for certain.",
    },
    "Intent Shown": {
        "name": "Intent Shown",
        "summary": "Each crit grants +1% crit damage for the fight (cap +20%).",
    },
    "Water Flows On": {
        "name": "Water Flows On",
        "summary": "After 20 s, gain +10 pp evade and each evade heals 1% of max health.",
    },
    "Let It Go": {
        "name": "Let It Go",
        "summary": "After 20 s, gain +20 status resistance as curses slide past you.",
    },
    "Two Halves": {
        "name": "Two Halves",
        "summary": "With Falling with Intent and Water Flows On, tune the switch time and gain +6% art speed.",
    },
    "Petal Rain": {
        "name": "Petal Rain",
        "summary": "Each art hit scatters Petal trigger hits scaled to its cooldown (c_trig 0.12 each, inside trig_budget).",
    },
    "Wind-Borne": {
        "name": "Wind-Borne",
        "summary": "Your Petal art hits apply 1 Wind debuff stack for 4 pulses.",
    },
    "Thorned Petals": {
        "name": "Thorned Petals",
        "summary": "Every 3rd hit applies 1 Bleed stack to the foe.",
    },
    "Fading Bloom": {
        "name": "Fading Bloom",
        "summary": "When your timed buff batches end or fade, each lost stack charges L5 +1 on your next hit (cap +30).",
    },
    "Lingering Colour": {
        "name": "Lingering Colour",
        "summary": "Your buff batches last +25% longer before beginning to fade.",
    },
    "Petals Fall Softly": {
        "name": "Petals Fall Softly",
        "summary": "When a buff batch ends, restore 1% of max health.",
    },
    "Lingering Scent": {
        "name": "Lingering Scent",
        "summary": "Debuffs and curses you apply linger after expiry (+35% status duration and lingering haze).",
    },
    "Faint Trace": {
        "name": "Faint Trace",
        "summary": "Your curses last +25% longer (within the 5-pulse clamp).",
    },
    "Scent of Spring": {
        "name": "Scent of Spring",
        "summary": "Over-healing lingers as +0.5% max health regeneration for 2 pulses.",
    },
    "Beautiful Because It Falls": {
        "name": "Beautiful Because It Falls",
        "summary": "Petal Rain scatters extra Petal trigger hits on every art firing outside normal cadence. Closes: Your arts' direct hits deal 40% less (L2 -40).",
    },
    "Never Quite Gone": {
        "name": "Never Quite Gone",
        "summary": "Lingering Scent holds +70% status duration and re-applies fading curses. Closes: Your direct hits deal 15% less (L2 -15) as initial shock softens.",
    },
    "The Last Bloom": {
        "name": "The Last Bloom",
        "summary": "Fading Bloom's L5 charge loses its cap and stacks freely as buffs decay. Closes: Your newly gained buff stacks start 30% smaller.",
    },

    # --- 5. hoang ---
    "Imperial Majesty": {
        "name": "Imperial Majesty",
        "summary": "Foes of lesser renown deal 10% dampened damage to you and suffer Slowed Time for the first 10 s.",
    },
    "Bow Before Me": {
        "name": "Bow Before Me",
        "summary": "The foe's first hit each fight is dampened by 30%.",
    },
    "Unbending Crown": {
        "name": "Unbending Crown",
        "summary": "Fear and charm effects on you are refused.",
    },
    "The Treasury": {
        "name": "The Treasury",
        "summary": "Collect 10% of earned spirit stones into a personal treasury growing 5% a year.",
    },
    "Royal Credit": {
        "name": "Royal Credit",
        "summary": "Shops extend credit to you up to a full season's income.",
    },
    "Spend to Rule": {
        "name": "Spend to Rule",
        "summary": "Spending treasury funds before a fight grants L4 +12.",
    },
    "Decree": {
        "name": "Decree",
        "summary": "At fight start issue an Imperial Decree: slow the foe (3 Slowed Time) and delay its opening art by 1.5 s.",
    },
    "Quick Decree": {
        "name": "Quick Decree",
        "summary": "Your Decrees fire even in ambushes and apply Withering at fight start.",
    },
    "Long Decree": {
        "name": "Long Decree",
        "summary": "Your Decrees endure longer (+25% curse duration).",
    },
    "Receive Tribute": {
        "name": "Receive Tribute",
        "summary": "Each region where you hold supremacy sends an annual tribute item.",
    },
    "Lesser Tribute": {
        "name": "Lesser Tribute",
        "summary": "Protected villages deliver spirit herbs each season.",
    },
    "Tribute of Arts": {
        "name": "Tribute of Arts",
        "summary": "Once per realm, regional tribute includes a rare technique scroll.",
    },
    "The Seat of Power": {
        "name": "The Seat of Power",
        "summary": "At your seat of power, damage taken is dampened by 25%.",
    },
    "Palace Array": {
        "name": "Palace Array",
        "summary": "Formations guarding your seat require zero upkeep.",
    },
    "Audience": {
        "name": "Audience",
        "summary": "Travelling NPCs visit your seat bearing trade and quest offers.",
    },
    "All under Heaven": {
        "name": "All under Heaven",
        "summary": "Imperial Majesty dampens all same-realm foes by 20% regardless of renown. Closes: Higher-realm foes deal 15% more damage to you (you refuse to bow).",
    },
    "Son of Heaven": {
        "name": "Son of Heaven",
        "summary": "Issue two Decrees at once, opening fights with Slowed Time, Withering, and Exposed. Closes: Every defeat forfeits 20% of your treasury.",
    },

    # --- 6. kiep ---
    "Court Disaster": {
        "name": "Court Disaster",
        "summary": "Take up to 3 pre-fight Trials; winning against equal or higher realm earns permanent Calamity Marks.",
    },
    "Easy Trial": {
        "name": "Easy Trial",
        "summary": "Your first Trial handicap each fight is half as harsh.",
    },
    "Brave Heart": {
        "name": "Brave Heart",
        "summary": "Fighting under self-imposed Trials grants L5 +16.",
    },
    "All or Nothing": {
        "name": "All or Nothing",
        "summary": "Gamble on a breakthrough at -10 pp chance to claim 3 bonus skill points on success.",
    },
    "Fall Softly": {
        "name": "Fall Softly",
        "summary": "Failed breakthroughs cost 25% less lifespan.",
    },
    "Try Again Sooner": {
        "name": "Try Again Sooner",
        "summary": "Cooldown after a failed breakthrough is 30% shorter.",
    },
    "What Does Not Kill": {
        "name": "What Does Not Kill",
        "summary": "Winning a fight below 10% health against an equal or higher realm foe grants a permanent Calamity Mark.",
    },
    "Aftermath Calm": {
        "name": "Aftermath Calm",
        "summary": "After surviving a tribulation, gain a season of +10% cultivation speed.",
    },
    "Lessons": {
        "name": "Lessons",
        "summary": "After surviving a defeat, deal +15% damage in your rematch against that foe.",
    },
    "Calamity Qi": {
        "name": "Calamity Qi",
        "summary": "Surviving near-death (<25% HP), Down refusals, or tribulation waves grants Calamity stacks (cap 9): -4% art cost and L5 +5 each.",
    },
    "Tribulation Drinker": {
        "name": "Tribulation Drinker",
        "summary": "In a tribulation fight, each lightning hit survived refills 5% max linh lực.",
    },
    "Disaster Ward": {
        "name": "Disaster Ward",
        "summary": "At 5+ Calamity stacks, gain +25 status resistance.",
    },
    "Ten Thousand Trials": {
        "name": "Ten Thousand Trials",
        "summary": "Calamity Marks cap rises to 60; at 30+ Marks gain broad all-damage resistance (+12 resist).",
    },
    "Mark of Survival": {
        "name": "Mark of Survival",
        "summary": "Each tribulation survived grants 2 Calamity Marks instead of 1.",
    },
    "Trial Memory": {
        "name": "Trial Memory",
        "summary": "Calamity Marks are never lost when a breakthrough fails.",
    },
    "Every Calamity Makes You Stronger": {
        "name": "Every Calamity Makes You Stronger",
        "summary": "Calamity Marks grant +0.5% damage each (modeled as L2 +15 when battle-scarred). Closes: You lose 6 Calamity Marks for each fight you lose.",
    },
    "Walk Into the Storm": {
        "name": "Walk Into the Storm",
        "summary": "Take up to 5 Trials per fight for L5 +30 and rapid Calamity Mark growth. Closes: You must accept at least 1 Trial in every foreseen fight.",
    },
    "Heaven's Gambler": {
        "name": "Heaven's Gambler",
        "summary": "All or Nothing rewards 5 free skill points on breakthrough success. Closes: A failed Gamble costs 10% of your Calamity Marks.",
    },
    "Calamity Incarnate": {
        "name": "Calamity Incarnate",
        "summary": "Every Calamity Qi event grants 2 stacks and raises the stack cap to 18. Closes: Your max health is 25% lower.",
    },

    # --- 7. lien ---
    "Out of the Mud": {
        "name": "Out of the Mud",
        "summary": "Each cleanse event grants L5 +4 for 10 s (stacking up to +40).",
    },
    "Untouched": {
        "name": "Untouched",
        "summary": "Each cleanse you perform removes 1 additional debuff stack.",
    },
    "Bloom in Dirt": {
        "name": "Bloom in Dirt",
        "summary": "While you carry 3+ distinct statuses, your health regeneration is 50% higher.",
    },
    "Pure Water": {
        "name": "Pure Water",
        "summary": "Every 8 s, automatically cleanse up to 15 debuff stacks from yourself.",
    },
    "Purifying Heal": {
        "name": "Purifying Heal",
        "summary": "Heals restoring 5%+ max health also cleanse 2 debuff stacks.",
    },
    "Clean Breath": {
        "name": "Clean Breath",
        "summary": "Immune to Stagnation dampening your recovery.",
    },
    "Lotus Throne": {
        "name": "Lotus Throne",
        "summary": "Each pulse untouched grows 1 Lotus Petal (cap 9), growing ward shields each pulse; direct health hits shed 2 Petals.",
    },
    "Opening Petals": {
        "name": "Opening Petals",
        "summary": "Start each fight with 3 Lotus Throne Petals already open.",
    },
    "Closed Bud": {
        "name": "Closed Bud",
        "summary": "At 9 Lotus Petals, gain +25 status resistance.",
    },
    "Lotus Seeds": {
        "name": "Lotus Seeds",
        "summary": "Every 6 s grow 1 Seed (cap 5); dropping below 35% health eats a Seed to heal 12% max health (up to 3 per fight).",
    },
    "Seed Ready": {
        "name": "Seed Ready",
        "summary": "Start each fight with 1 Lotus Seed ready.",
    },
    "Bitter Heart": {
        "name": "Bitter Heart",
        "summary": "Eating a Lotus Seed also cleanses 3 debuff stacks.",
    },
    "Calming Scent": {
        "name": "Calming Scent",
        "summary": "Every 3 s, apply 1 Slowed Time stack to the foe to calm its tempo.",
    },
    "Clear Mind in Battle": {
        "name": "Clear Mind in Battle",
        "summary": "Heart demon gained from fights is 30% lower.",
    },
    "Soothing": {
        "name": "Soothing",
        "summary": "Fear and charm effects cannot take hold on you.",
    },
    "Untouched by the Mud": {
        "name": "Untouched by the Mud",
        "summary": "Cleanse 3 debuff stacks every pulse automatically, feeding Out of the Mud. Closes: Your hits deal 25% less (L2 -25).",
    },
    "Blue Lotus Throne": {
        "name": "Blue Lotus Throne",
        "summary": "Lotus Throne grows 2 Petals per untouched pulse up to cap 15. Closes: Your arts cost 20% more linh lực.",
    },
    "Seed of Rebirth": {
        "name": "Seed of Rebirth",
        "summary": "At the Down step, consume all grown Seeds to refuse Down and heal 12% per Seed. Closes: Lotus Seeds grow slower (every 9 s instead of 6 s).",
    },
    "Heart of the Lotus": {
        "name": "Heart of the Lotus",
        "summary": "Immune to heart demon in fights and gain +40 status resistance. Closes: Your hits deal 15% less (L2 -15).",
    },

    # --- 8. phe ---
    "Swallow Heaven": {
        "name": "Swallow Heaven",
        "summary": "Your Force hits siphon 1.5% of the foe's max linh lực directly to you (once per pulse).",
    },
    "Sip": {
        "name": "Sip",
        "summary": "Hits on a foe above 80% linh lực burn an extra 1% of its max linh lực to you.",
    },
    "Waterlogged Prey": {
        "name": "Waterlogged Prey",
        "summary": "A target at 0 linh lực takes L5 +15 from your hits.",
    },
    "Digest": {
        "name": "Digest",
        "summary": "Each equal-or-higher cultivator defeated permanently grants +1% to your highest core stat (cap +10% per realm).",
    },
    "Aftertaste": {
        "name": "Aftertaste",
        "summary": "For the first 10 s of a fight, your linh lực regeneration gains +0.01/s.",
    },
    "Eat the Core": {
        "name": "Eat the Core",
        "summary": "Beast cores consumed yield 25% more nourishment.",
    },
    "Hunger": {
        "name": "Hunger",
        "summary": "Each pulse without landing an art hit builds 1 Hunger (cap 15); your next art hit spends it for L5 +4 and +1% health leech each.",
    },
    "Starved": {
        "name": "Starved",
        "summary": "While your linh lực is below 30%, gain +8% health leech.",
    },
    "Feeding Frenzy": {
        "name": "Feeding Frenzy",
        "summary": "After spending 8+ Hunger, gain L5 +15 for 4 s.",
    },
    "Poison Is Food": {
        "name": "Poison Is Food",
        "summary": "Turn accumulated pill toxicity into combat L5 (up to +25 L5) while keeping the toxins inside.",
    },
    "Overdose Tolerance": {
        "name": "Overdose Tolerance",
        "summary": "Your pill toxicity penalty threshold rises by 15%.",
    },
    "Chew the Dregs": {
        "name": "Chew the Dregs",
        "summary": "Failed pills you brew can still be eaten for half effect.",
    },
    "Devour Soul": {
        "name": "Devour Soul",
        "summary": "Each soul hit erodes the foe's soul resistance by -3 (stacking up to -24) and strengthens your soul strikes.",
    },
    "Soul Belch": {
        "name": "Soul Belch",
        "summary": "After 4+ soul hits landed, gain +12% art speed.",
    },
    "Taste of Fear": {
        "name": "Taste of Fear",
        "summary": "Every 3rd soul hit applies 1 Slackened Soul stack.",
    },
    "Everything Is Food": {
        "name": "Everything Is Food",
        "summary": "Gain +15% health leech on all attacks as every wound feeds you. Closes: You cannot regenerate health or receive external heals (-100% healing taken).",
    },
    "Swallowing Heaven": {
        "name": "Swallowing Heaven",
        "summary": "When the foe falls below 10% linh lực, bypass 40% of its ward shields and drain its remaining reserves. Closes: Your own wards bill 30% more linh lực.",
    },
    "Bottomless Hunger": {
        "name": "Bottomless Hunger",
        "summary": "Hunger's cap rises from 15 to 25 for massive gorge bursts. Closes: While Hunger exceeds 10, your health regeneration is dampened by 75%.",
    },
    "The Poison Saint's Gut": {
        "name": "The Poison Saint's Gut",
        "summary": "Pill toxicity ceases to harm you and Poison Is Food surges to L5 +45. Closes: Your max health and max linh lực are 25% lower from carrying raw toxins.",
    },

    # --- 9. quy ---
    "Ghost Servant": {
        "name": "Ghost Servant",
        "summary": "Bind a ghost companion whose attacks strike as Soul blows bypassing standard wards.",
    },
    "Restless Servant": {
        "name": "Restless Servant",
        "summary": "Your companion launches into combat early (+15% companion speed).",
    },
    "Chill Touch": {
        "name": "Chill Touch",
        "summary": "Every 4th companion hit applies 1 Slackened Soul stack.",
    },
    "Possess": {
        "name": "Possess",
        "summary": "Your soul hits Possess the foe (8 s cooldown), reflecting 30% of its next strike back upon itself.",
    },
    "Lingering Presence": {
        "name": "Lingering Presence",
        "summary": "Possessed foes suffer +25% longer curse duration.",
    },
    "Puppet's Fumble": {
        "name": "Puppet's Fumble",
        "summary": "When you land a soul hit, apply Heavy Breath so the foe's arts cost 25% more.",
    },
    "Haunt": {
        "name": "Haunt",
        "summary": "A defeat leaves a haunting curse on the victor: -5% fortune for a year and opening health drain.",
    },
    "Curse on the Killer": {
        "name": "Curse on the Killer",
        "summary": "Curses you apply resist cleansing (curse_fast).",
    },
    "Ghostly Wail": {
        "name": "Ghostly Wail",
        "summary": "When you fall below 30% health, inflict Withering on the foe (once per fight).",
    },
    "Ghost Fire": {
        "name": "Ghost Fire",
        "summary": "Your soul hits kindle Ghost Fire, searing the target with follow-up soul pulses (once per 3 s).",
    },
    "Cold Glow": {
        "name": "Cold Glow",
        "summary": "After landing a soul hit, gain +10 soul resistance for 4 s.",
    },
    "Will-o'-Wisp Lure": {
        "name": "Will-o'-Wisp Lure",
        "summary": "Your soul hits apply Off Guard for 1 pulse, stripping enemy evade.",
    },
    "Open the Ghost Gate": {
        "name": "Open the Ghost Gate",
        "summary": "Every 5 s a wandering spirit emerges from the Ghost Gate to deal a soul trigger strike (c_trig 0.35).",
    },
    "Ghost Month": {
        "name": "Ghost Month",
        "summary": "During the seventh month, your soul attacks gain +15% power.",
    },
    "Shut the Gate": {
        "name": "Shut the Gate",
        "summary": "Soul damage you take is dampened by 15%.",
    },
    "The Dead Fight for You": {
        "name": "The Dead Fight for You",
        "summary": "Your ghost companion's power share rises (+30% companion power) and its strikes trigger Possession. Closes: You cannot slot soul arts yourself.",
    },
    "Netherworld": {
        "name": "Netherworld",
        "summary": "Ghost Gate and companion strikes kindle Ghost Fire freely (+25% x_soul). Closes: Your non-soul hits deal 30% less (L2 -30).",
    },
    "Puppet of the Dead": {
        "name": "Puppet of the Dead",
        "summary": "Possession reflects 60% of enemy strikes back onto the attacker. Closes: Possession's reapply lockout lengthens to 12 s.",
    },
    "Undying Grudge": {
        "name": "Undying Grudge",
        "summary": "Haunt triggers even on flight or draw and drains 2% max health; at Down unleash a final soul curse. Closes: Your max health is 25% lower.",
    },

    # --- 10. tam ---
    "Turn the Demon": {
        "name": "Turn the Demon",
        "summary": "Fight your mirror heart demon directly to strip 30 heart demon and claim a permanent Turned Demon bonus (cap 10).",
    },
    "Know Your Demon": {
        "name": "Know Your Demon",
        "summary": "Reveal your exact heart demon count and upcoming trial thresholds.",
    },
    "Demon's Lesson": {
        "name": "Demon's Lesson",
        "summary": "Each Turned Demon grants +2% comprehension.",
    },
    "Dao Heart": {
        "name": "Dao Heart",
        "summary": "Your Dao Heart strengthens breakthrough demon checks and adds +15 soul resistance in battle.",
    },
    "Steady Heart": {
        "name": "Steady Heart",
        "summary": "No single event can raise your heart demon by more than 10.",
    },
    "Heart Ward": {
        "name": "Heart Ward",
        "summary": "While your Dao Heart holds steady, Charmed effects are refused.",
    },
    "Question the Heart": {
        "name": "Question the Heart",
        "summary": "Once per season in seclusion, reflect on past choices for a seasonal comprehension, speed, or breakthrough boon.",
    },
    "Clear Doubts": {
        "name": "Clear Doubts",
        "summary": "Gain +5% comprehension while your heart demon stays below 20.",
    },
    "Right Question": {
        "name": "Right Question",
        "summary": "Question the Heart unlocks a fourth enlightened answer.",
    },
    "Resolve": {
        "name": "Resolve",
        "summary": "Above 50% health gain +15 status resistance and steady cleansing; below 50% health gain +25 status resistance.",
    },
    "Unwavering": {
        "name": "Unwavering",
        "summary": "Reflect and refuse the first curse directed at you each fight.",
    },
    "Resolve Rewarded": {
        "name": "Resolve Rewarded",
        "summary": "Winning a fight while bearing 3+ curses grants +1 permanent Dao Heart.",
    },
    "Sudden Clarity": {
        "name": "Sudden Clarity",
        "summary": "Winning against a higher realm or below 20% health grants Clarity (+15% next seclusion progress).",
    },
    "Clear Morning": {
        "name": "Clear Morning",
        "summary": "Seclusion progress gains an extra +5% in the season following Clarity.",
    },
    "Clear in Battle": {
        "name": "Clear in Battle",
        "summary": "While heart demon is below 20, gain +5 pp accuracy.",
    },
    "No Demon Left Inside": {
        "name": "No Demon Left Inside",
        "summary": "Turn the Demon applies to every heart-demon trial and Turned Demons cap at 20 (+20 soul res). Closes: You can never draw combat power from heart demon.",
    },
    "Heart Like a Mirror": {
        "name": "Heart Like a Mirror",
        "summary": "Dao Heart's breakthrough bonus rises to +8 pp and grants +15% dampen against soul strikes. Closes: Heart demon gained from defeats is doubled.",
    },
    "Ask and Be Answered": {
        "name": "Ask and Be Answered",
        "summary": "Question the Heart triggers once per month instead of once per season. Closes: Your seclusion time per season is reduced by 20%.",
    },

    # --- 11. thai_duong ---
    "Sunrise": {
        "name": "Sunrise",
        "summary": "For the first 8 s, your Fire hits deal L5 +35 and apply 3 extra Burn stacks for 6 pulses.",
    },
    "Crow Takes Wing": {
        "name": "Crow Takes Wing",
        "summary": "Gain +40% opening haste at fight start so your first Fire art lands fast.",
    },
    "Early Warmth": {
        "name": "Early Warmth",
        "summary": "Start each fight with 10 Fire buff stacks for 8 pulses.",
    },
    "High Noon": {
        "name": "High Noon",
        "summary": "From 15 s to 25 s, your hits deal L5 +50 and cannot be evaded.",
    },
    "Long Noon": {
        "name": "Long Noon",
        "summary": "High Noon's zenith carries into 25-28 s with L5 +35.",
    },
    "Sunstroke": {
        "name": "Sunstroke",
        "summary": "During High Noon (15-28 s), your crits inflict Exposed.",
    },
    "Scorching Sun": {
        "name": "Scorching Sun",
        "summary": "Your Fire hits inflict Exposed (once per 3 s), while your Light hits kindle 4 Burn stacks for 6 pulses.",
    },
    "Sun-Bleached": {
        "name": "Sun-Bleached",
        "summary": "Against an Exposed foe, your Fire hits penetrate +20 Fire resistance.",
    },
    "Light Feeds Fire": {
        "name": "Light Feeds Fire",
        "summary": "Each Light hit grants 1 Fire buff stack for 6 pulses.",
    },
    "Corona": {
        "name": "Corona",
        "summary": "While holding 20+ Fire buff stacks, each pulse radiates Burn stacks onto the foe (1 per 10 Fire buffs, 4 pulses).",
    },
    "Heat Haze": {
        "name": "Heat Haze",
        "summary": "While holding 20+ Fire buff stacks, your Fire hits apply 2 Earth accuracy-haze stacks for 3 pulses.",
    },
    "Radiant Body": {
        "name": "Radiant Body",
        "summary": "Each 2 Fire buff stacks you hold grant +1 Fire resistance.",
    },
    "Last Blaze": {
        "name": "Last Blaze",
        "summary": "Below 30% health, your Fire and Light hits gain L5 +45 and your Fire buffs surge.",
    },
    "Setting Sun": {
        "name": "Setting Sun",
        "summary": "Once per fight upon falling below 30% health, gain 20 Fire buff stacks for 10 pulses.",
    },
    "Afterglow": {
        "name": "Afterglow",
        "summary": "Once per fight after enduring 5 s below 30% health, restore 10% max health.",
    },
    "A Sun That Never Sets": {
        "name": "A Sun That Never Sets",
        "summary": "High Noon extends across 10-30 s with L5 +50 and unevadable strikes. Closes: Before 10 s your hits deal 30% less (L2 -30).",
    },
    "Golden Crow": {
        "name": "Golden Crow",
        "summary": "Corona activates at just 10 Fire buff stacks and radiates double Burn stacks every pulse. Closes: Your direct Fire hits deal 20% less (L2 -20).",
    },
    "Ten Suns": {
        "name": "Ten Suns",
        "summary": "Scorching Sun's Exposed lasts 2 pulses and Light hits apply double Burn stacks. Closes: Your max health is 20% lower.",
    },
    "Twilight Sovereign": {
        "name": "Twilight Sovereign",
        "summary": "Last Blaze ignites early at 50% health instead of 30%. Closes: You cannot heal above 60% health.",
    },

    # --- 12. the_oath ---
    "Oath to Heaven": {
        "name": "Oath to Heaven",
        "summary": "Swear up to 3 lifelong self-oaths; each kept oath grants permanent damage (+10 L5) and resolve.",
    },
    "Witnessed Oath": {
        "name": "Witnessed Oath",
        "summary": "Your first kept oath yields +50% stronger combat blessing (+5 L5).",
    },
    "Oath Strength": {
        "name": "Oath Strength",
        "summary": "Gain +10 status resistance while your oaths stand unbroken.",
    },
    "Heaven-Bound Contract": {
        "name": "Heaven-Bound Contract",
        "summary": "NPC contracts are enforced by heaven: breakers suffer a year-long curse while you gain a fortunate encounter.",
    },
    "Good Terms": {
        "name": "Good Terms",
        "summary": "Mission rewards earned from formal contracts pay +15%.",
    },
    "Read the Fine Print": {
        "name": "Read the Fine Print",
        "summary": "Reveal hidden costs and strings attached in event offers.",
    },
    "Heaven Witnesses": {
        "name": "Heaven Witnesses",
        "summary": "Foes who have broken an oath or contract take +20% damage from your strikes.",
    },
    "Clear Record": {
        "name": "Clear Record",
        "summary": "While you have never broken an oath, heart demon gain is 15% lower.",
    },
    "Perjurer's Bane": {
        "name": "Perjurer's Bane",
        "summary": "Curses you lay on oath-breakers resist cleansing (curse_fast).",
    },
    "Sworn Siblings": {
        "name": "Sworn Siblings",
        "summary": "Swear brotherhood with up to 3 NPCs who aid you with items, rumours, and rescues in world events.",
    },
    "Sibling's Gift": {
        "name": "Sibling's Gift",
        "summary": "Each sworn sibling sends a yearly gift.",
    },
    "Avenge": {
        "name": "Avenge",
        "summary": "Against a sworn sibling's killer, deal +25% damage.",
    },
    "Call In a Debt": {
        "name": "Call In a Debt",
        "summary": "Call in favours from NPCs you saved or spared for items, technique copies, or safe shelter.",
    },
    "Spared Foe": {
        "name": "Spared Foe",
        "summary": "Sparing a defeated NPC binds them in a debt of gratitude.",
    },
    "Interest": {
        "name": "Interest",
        "summary": "Uncollected debts older than 5 years pay double when called in.",
    },
    "A Word Is Law": {
        "name": "A Word Is Law",
        "summary": "Swear up to 5 lifelong oaths for L2 +16 permanent combat authority. Closes: Breaking any oath forfeits 10 years of lifespan on top of normal penalties.",
    },
    "Heaven Is My Witness": {
        "name": "Heaven Is My Witness",
        "summary": "Heaven Witnesses' wrath doubles (+20 L5 against dishonourable or cursed foes). Closes: You can never take deceitful contract choices in world events.",
    },

    # --- 13. ti ---
    "The Red Thread": {
        "name": "The Red Thread",
        "summary": "Tie a red thread of fate to an NPC once a year to guarantee fortunate encounters and read their destiny.",
    },
    "Lucky Knot": {
        "name": "Lucky Knot",
        "summary": "Fortunate encounters through a Red Thread NPC grant an extra reward roll.",
    },
    "Thread of Return": {
        "name": "Thread of Return",
        "summary": "Once per season, follow your silk thread straight back to your cave abode.",
    },
    "Bind": {
        "name": "Bind",
        "summary": "Your hits snare the foe with Bound and Slowed Time, locking escape and slowing enemy tempo.",
    },
    "Snag": {
        "name": "Snag",
        "summary": "Your first hit each fight immediately applies Bound and 2 Slowed Time stacks.",
    },
    "Tighten": {
        "name": "Tighten",
        "summary": "A Bound or heavily slowed foe takes L5 +12 from your Physical hits.",
    },
    "Webs": {
        "name": "Webs",
        "summary": "Lay 3 prepared Webs that snap when struck (3 charges), unleashing Physical trigger strikes and binding the foe.",
    },
    "Quick Web": {
        "name": "Quick Web",
        "summary": "Lay +1 Web at fight start even when caught in a blind fight.",
    },
    "Web Remembers": {
        "name": "Web Remembers",
        "summary": "After 10 s, a snapped Web re-weaves itself once.",
    },
    "Strings Attached": {
        "name": "Strings Attached",
        "summary": "Tether a string to enemy tempo: when struck (once per 3 s), your tied thread snaps back for a free Physical hit (c_trig 0.5).",
    },
    "Jerk the String": {
        "name": "Jerk the String",
        "summary": "After Strings Attached fires, your hits deal L5 +10 for 2 s.",
    },
    "Cut Strings": {
        "name": "Cut Strings",
        "summary": "Immune to enemy Silence cutting off your tethered string.",
    },
    "Seamless Robe": {
        "name": "Seamless Robe",
        "summary": "Every time your Webs or Strings snap (once per 3 s), weave 3% max health back into your body shield.",
    },
    "Silk Lining": {
        "name": "Silk Lining",
        "summary": "While unfired Webs remain standing, your body shield holds +15% stronger.",
    },
    "Thread Snare": {
        "name": "Thread Snare",
        "summary": "When your body shield breaks, ensnare the attacker with Bound and 3 Slowed Time stacks.",
    },
    "Every Thread Leads to You": {
        "name": "Every Thread Leads to You",
        "summary": "Weave 6 Webs instead of 3 at fight start for relentless trap volleys. Closes: Your own arts deal 25% less (L2 -25).",
    },
    "The Spider Queen": {
        "name": "The Spider Queen",
        "summary": "Bind applies double Slowed Time stacks and strips enemy evade (-10 pp evade). Closes: Your curses last half as long (-50% status duration).",
    },
    "Master of Strings": {
        "name": "Master of Strings",
        "summary": "Strings Attached doubles its snap cadence (once per 1.5 s) with two tethered threads. Closes: You cannot slot more than 3 arts.",
    },

    # --- 14. tinh_cam ---
    "Joy": {
        "name": "Joy",
        "summary": "Each crit or 3%+ heal puts you into Joy for 4 s: +20% art speed and +15% healing.",
    },
    "Good Spirits": {
        "name": "Good Spirits",
        "summary": "Begin every fight already in the Joy mood for 4 s.",
    },
    "Shared Joy": {
        "name": "Shared Joy",
        "summary": "While in Joy, your companion attacks 15% faster.",
    },
    "Anger": {
        "name": "Anger",
        "summary": "Each significant hit taken builds 1 Anger (cap 15), granting L5 +3 per Anger stack.",
    },
    "Quick Temper": {
        "name": "Quick Temper",
        "summary": "The first hit you take each fight immediately grants 3 Anger stacks.",
    },
    "Cold Fury": {
        "name": "Cold Fury",
        "summary": "At 10+ Anger, your fury holds steady and grants +10% crit damage.",
    },
    "Sorrow": {
        "name": "Sorrow",
        "summary": "Taking a heavy hit enters Sorrow for 6 s: inflicts Withering once and extends curse duration +25%.",
    },
    "Weep": {
        "name": "Weep",
        "summary": "Entering Sorrow cleanses 3 debuff stacks from yourself.",
    },
    "Shared Grief": {
        "name": "Shared Grief",
        "summary": "While in Sorrow, your Cold hits apply 2 Ice stacks for 6 pulses.",
    },
    "Love": {
        "name": "Love",
        "summary": "Companion strikes grow stronger with your missing health (+1% per 5% missing, cap +20%) and heal you 0.5% max health.",
    },
    "Together": {
        "name": "Together",
        "summary": "Your companion opens battle swiftly (+15% companion speed).",
    },
    "Protective": {
        "name": "Protective",
        "summary": "While in Love, incoming hits on you are dampened by 8%.",
    },
    "Fear": {
        "name": "Fear",
        "summary": "Your crits shake the foe's nerve, delaying its next art timer by 0.5 s and applying Slowed Time.",
    },
    "Nervous Foe": {
        "name": "Nervous Foe",
        "summary": "At fight start, delay the foe's first art timer by 0.5 s.",
    },
    "Smell of Fear": {
        "name": "Smell of Fear",
        "summary": "Your hits on a frightened or slowed foe deal L5 +12.",
    },
    "Every Feeling, Mastered": {
        "name": "Every Feeling, Mastered",
        "summary": "Hold Joy, Anger, Sorrow, and Love simultaneously at 40% harmonious resonance (+8% speed, +12 L5, +8% healing). Closes: No individual mood ever reaches full peak value.",
    },
    "Burning Anger": {
        "name": "Burning Anger",
        "summary": "Anger's cap rises to 25 and never decays once built. Closes: You can never enter Joy or Love, and your heals are halved (-50% healing).",
    },
    "Love Unto Death": {
        "name": "Love Unto Death",
        "summary": "Love's companion power bonus doubles (+1% per 2% missing health, cap +40%). Closes: You cannot heal yourself with healing arts (-100% healing from arts).",
    },

    # --- 15. vo_tinh ---
    "Cut All Ties": {
        "name": "Cut All Ties",
        "summary": "Gain zero heart demon in fights; charm, fear, and mood-reading effects cannot affect you.",
    },
    "No Regrets": {
        "name": "No Regrets",
        "summary": "Heart demon gained from world events decays twice as fast.",
    },
    "Unmoved by Pleas": {
        "name": "Unmoved by Pleas",
        "summary": "Charmed effects directed at you are always refused.",
    },
    "Steady Power": {
        "name": "Steady Power",
        "summary": "Replace volatile swings with an always-on flat L5 +15 bonus from the first instant to the last.",
    },
    "Measured": {
        "name": "Measured",
        "summary": "Your strikes stay exact (+5 pp accuracy and +3 pp crit chance).",
    },
    "No Peaks": {
        "name": "No Peaks",
        "summary": "Blunt enemy spikes and execute surges (+10% dampen taken while wounded).",
    },
    "Forget Feeling, Find the Way": {
        "name": "Forget Feeling, Find the Way",
        "summary": "Detachment sharpens study: gain +1% comprehension per 10 heart demon below 50 (cap +5%).",
    },
    "Distant": {
        "name": "Distant",
        "summary": "Interrupted seclusion loses half as much cultivation progress.",
    },
    "Above It All": {
        "name": "Above It All",
        "summary": "Gain +1 pp on breakthrough heart-demon checks.",
    },
    "Heartless Strength": {
        "name": "Heartless Strength",
        "summary": "With no companion attached, deal L5 +15 and gain +10% x_soul.",
    },
    "Travel Light": {
        "name": "Travel Light",
        "summary": "With no companion attached, travel 10% faster across the world.",
    },
    "No One to Lose": {
        "name": "No One to Lose",
        "summary": "With no companion attached, heart demon from loss events is 0.",
    },
    "Heart of Stone": {
        "name": "Heart of Stone",
        "summary": "Immune to Silence and halve the burden of incoming curses (+30 status resistance).",
    },
    "Unblinking": {
        "name": "Unblinking",
        "summary": "Shrug off Exposed armour shreds (+35 resist while Exposed).",
    },
    "Unshaken": {
        "name": "Unshaken",
        "summary": "Incoming timer pushbacks are halved (+50 timer resistance).",
    },
    "Heaven Has No Heart": {
        "name": "Heaven Has No Heart",
        "summary": "Steady Power's always-on flat bonus rises to L5 +25. Closes: Your conditional L5 effects from other Ways do nothing.",
    },
    "The Highest Forget Feeling": {
        "name": "The Highest Forget Feeling",
        "summary": "Curses on you are cut short (+50 status resistance and Charmed/Silence immunity). Closes: You cannot form bonds (Dao partners, sworn siblings, disciples, or companions).",
    },
    "Stone Heart, Iron Hand": {
        "name": "Stone Heart, Iron Hand",
        "summary": "Heart of Stone grants immunity to rule-altering curses (Silence, Sealed Meridian, Slowed Time, Bound). Closes: Your heals are halved (-50% healing taken).",
    },

    # --- 16. vuc ---
    "Unfold the Domain": {
        "name": "Unfold the Domain",
        "summary": "At 10 s unfold your Domain for 12 s (costing 20% linh lực): gain L4 +20 while standing inside.",
    },
    "Quick Unfolding": {
        "name": "Quick Unfolding",
        "summary": "Your Domain opens earlier (from 7 s onward, adding L4 +10 early).",
    },
    "Lingering Domain": {
        "name": "Lingering Domain",
        "summary": "Your Domain holds for 3 s longer (extending L4 +15 to 25 s).",
    },
    "Domain Rules": {
        "name": "Domain Rules",
        "summary": "While your Domain is unfolded (10-22 s), impose Bright Ground (Exposed) and Heavy Air (0.5 s timer delay).",
    },
    "Third Rule": {
        "name": "Third Rule",
        "summary": "Impose a third Rule inside your Domain: your hits cannot be evaded.",
    },
    "Rule Echo": {
        "name": "Rule Echo",
        "summary": "Domain Rules echo 2 s after folding (applying Exposed at 22 s).",
    },
    "Domain Pressure": {
        "name": "Domain Pressure",
        "summary": "Each pulse the foe stands inside your Domain (10-22 s), apply 1 Slowed Time and 1 Sundered stack.",
    },
    "Pressure Point": {
        "name": "Pressure Point",
        "summary": "The opening pulse of your Domain inflicts Sealed Meridian on the foe.",
    },
    "No Room to Breathe": {
        "name": "No Room to Breathe",
        "summary": "Inside your Domain, suffocate enemy regeneration with Stagnation.",
    },
    "Sanctuary": {
        "name": "Sanctuary",
        "summary": "Inside your Domain (10-22 s), damage taken is dampened 20% and regeneration of both pools doubles.",
    },
    "Safe Unfolding": {
        "name": "Safe Unfolding",
        "summary": "Unfolding your Domain at 10 s cleanses 5 debuff stacks.",
    },
    "Domain Shield": {
        "name": "Domain Shield",
        "summary": "When your Domain folds at 22 s, restore a 4% max health body shield.",
    },
    "Domain Lord": {
        "name": "Domain Lord",
        "summary": "Your Domain counts as your chosen home ground even in blind fights (+12 L4 inside the Domain).",
    },
    "Carry the Ground": {
        "name": "Carry the Ground",
        "summary": "In blind encounters, unfold early at 6 s with +8 L4.",
    },
    "Ground Memory": {
        "name": "Ground Memory",
        "summary": "Formations laid this season lend +8 L4 power inside your Domain.",
    },
    "Within My Domain, I Decide": {
        "name": "Within My Domain, I Decide",
        "summary": "Unfold your Domain twice per fight (10-22 s and 28-40 s) with L4 +25 and full Rules. Closes: Outside your Domain, your hits deal 25% less (L2 -25).",
    },
    "Endless Domain": {
        "name": "Endless Domain",
        "summary": "Once unfolded at 15 s, your Domain never folds for the rest of the fight (permanent L4 +25). Closes: Costs 40% max linh lực to unfold and cannot open before 15 s.",
    },
    "Domain of Crushing Heaven": {
        "name": "Domain of Crushing Heaven",
        "summary": "Domain Pressure doubles its curse application (2 Slowed Time and 2 Sundered per pulse). Closes: You cannot evade or escape while inside your Domain.",
    },
}
