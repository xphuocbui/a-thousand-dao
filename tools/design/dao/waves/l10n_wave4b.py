#!/usr/bin/env python3
"""L10n overlays (vi / en) for Wave 4b combat_effects keys (12 Open Ways, 223 effects)."""
from __future__ import annotations

L10N_VI_EFFECTS: dict[str, dict[str, str]] = {
    # === phong_nguyet (18) ===
    "Wind Carries Petals": {
        "name": "Gió Cuốn Cánh Hoa",
        "summary": "Mỗi chiêu thức xuất ra giúp lần hồi phục kế tiếp +10% (tối đa +50%), và mỗi lần hồi phục giúp chiêu thức kế tiếp +5% tốc độ xuất chiêu (tối đa +25%).",
    },
    "Light Breeze": {
        "name": "Gió Nhẹ",
        "summary": "Khi khí huyết trên 70%, nhận +5% tốc độ xuất chiêu.",
    },
    "Wind Beauty": {
        "name": "Phong Mỹ Nhân",
        "summary": "+5% tốc độ xuất chiêu; tính là một Mỹ Nhân cho Tứ Đại Mỹ Nhân.",
    },
    "Flowers Bloom on the Crit": {
        "name": "Hoa Nở Khi Bạo Kích",
        "summary": "Đòn bạo kích hồi phục 1.5% khí huyết tối đa (tối đa mỗi 0.5 giây một lần).",
    },
    "Fragrance": {
        "name": "Hương Thơm",
        "summary": "Lần hồi phục vượt quá 3% khí huyết tối đa ban +2 điểm % tỉ lệ bạo kích trong 3 giây.",
    },
    "Flower Beauty": {
        "name": "Hoa Mỹ Nhân",
        "summary": "+8% hiệu quả hồi phục; tính là một Mỹ Nhân cho Tứ Đại Mỹ Nhân.",
    },
    "Snow Falls Silently": {
        "name": "Tuyết Rơi Vô Thanh",
        "summary": "Đòn bạo kích gây thêm +1% sát thương bạo kích mỗi tầng Băng trên mục tiêu (tối đa +40%).",
    },
    "Cold Clarity": {
        "name": "Băng Tâm Thanh Tĩnh",
        "summary": "Lượng tâm ma nhận từ chiến đấu giảm 20%.",
    },
    "Snow Beauty": {
        "name": "Tuyết Mỹ Nhân",
        "summary": "Đòn đánh hệ Hàn gắn 1 tầng Băng trong 6 nhịp; tính là một Mỹ Nhân cho Tứ Đại Mỹ Nhân.",
    },
    "Moon-Viewing Strike": {
        "name": "Thưởng Nguyệt Nhất Kích",
        "summary": "Đòn bạo kích đầu tiên mỗi 5 giây gây L5 +40.",
    },
    "Moon Watch": {
        "name": "Vọng Nguyệt",
        "summary": "Khi không bạo kích trong 3 giây, nhận +5 điểm % tỉ lệ bạo kích.",
    },
    "Moon Beauty": {
        "name": "Nguyệt Mỹ Nhân",
        "summary": "+2 điểm % tỉ lệ bạo kích; tính là một Mỹ Nhân cho Tứ Đại Mỹ Nhân.",
    },
    "The Four Beauties": {
        "name": "Tứ Đại Mỹ Nhân",
        "summary": "Mỗi nút phụ Mỹ Nhân sở hữu giúp đòn bạo kích gây L5 +8 (đủ bốn nút: +32) và hồi 0.5% linh lực tối đa.",
    },
    "Two Beauties": {
        "name": "Song Mỹ",
        "summary": "Khi có từ 2 Mỹ Nhân trở lên, nhận +3 điểm % tỉ lệ bạo kích.",
    },
    "Four Together": {
        "name": "Tứ Mỹ Tề Tụ",
        "summary": "Khi có đủ 4 Mỹ Nhân, sát thương bạo kích phải chịu giảm 20%.",
    },
    "Beauty Is the Blade": {
        "name": "Hồng Nhan Thị Đao",
        "summary": "Giới hạn bội số bạo kích tăng thêm +0.3 khi giữ đủ bốn Mỹ Nhân. Đánh đổi: Đòn không bạo kích gây ít hơn 25% sát thương (L2 -25).",
    },
    "Wind, Flowers, Snow, Moon": {
        "name": "Phong Hoa Tuyết Nguyệt",
        "summary": "Mỗi nút phụ Mỹ Nhân sở hữu được tính hai lần cho Tứ Đại Mỹ Nhân. Đánh đổi: Hiệu quả hồi phục giảm 25% và sát thương bạo kích -15%.",
    },
    "Flowers on the Crit": {
        "name": "Hoa Khai Bạo Kích",
        "summary": "Hoa Nở Khi Bạo Kích hồi phục 2.5% khí huyết tối đa (tối đa mỗi 0.5 giây một lần). Đánh đổi: Khí huyết tối đa giảm 25%.",
    },

    # === quang (19) ===
    "Laid Bare": {
        "name": "Phơi Bày",
        "summary": "Đòn đánh hệ Quang gắn Lộ Sơ Hở; nếu mục tiêu đã chịu Lộ Sơ Hở của ngươi, kéo dài thêm 1 nhịp (tối đa 6 nhịp).",
    },
    "Lingering Light": {
        "name": "Dư Quang",
        "summary": "Lộ Sơ Hở do ngươi gắn lên mục tiêu đang có Lộ Sơ Hở kéo dài thêm 1 nhịp.",
    },
    "Sunlit": {
        "name": "Ánh Dương Chiếu Rọi",
        "summary": "Đòn đánh không thuộc hệ Quang gây L5 +10 lên mục tiêu đang chịu Lộ Sơ Hở.",
    },
    "Dispel": {
        "name": "Xua Tan",
        "summary": "Mỗi đòn hệ Quang gỡ 3 tầng tăng ích của địch (mỗi nhịp một lần); nhận L5 +1 mỗi tầng vừa gỡ gần đây (tối đa +30).",
    },
    "Clean Light": {
        "name": "Tịnh Quang",
        "summary": "Mỗi đòn hệ Quang đánh trúng sẽ thanh tẩy 1 tầng bất lợi trên bản thân.",
    },
    "Unshadowed": {
        "name": "Vô Ảnh",
        "summary": "Hình phạt chính xác từ Bóng Tối và mù lòa lên ngươi giảm một nửa.",
    },
    "First Light": {
        "name": "Sơ Quang",
        "summary": "Trong 6 giây đầu trận, mọi đòn đánh trúng đều gắn Lộ Sơ Hở và kẻ địch không thể né tránh.",
    },
    "Lit Path": {
        "name": "Quang Lộ",
        "summary": "Chiêu thức hệ Quang đầu tiên mỗi trận xuất chiêu sớm hơn 1 giây.",
    },
    "Day Breaks": {
        "name": "Phá Hiểu",
        "summary": "Đòn bạo kích trong 10 giây đầu trận gắn Lộ Sơ Hở trong 1 nhịp.",
    },
    "Halo": {
        "name": "Quang Hoàn",
        "summary": "Hộ thuẫn của ngươi cũng chặn sát thương Hỗn Độn ở mức 40% và Thần Hồn ở mức 20%, tăng +1% độ bền hộ thuẫn mỗi đòn chặn hoàn toàn (tối đa +30%).",
    },
    "Radiant Guard": {
        "name": "Hào Quang Hộ Thể",
        "summary": "Khi hộ thuẫn chặn một đòn Hỗn Độn, gắn Lộ Sơ Hở lên kẻ tấn công trong 1 nhịp.",
    },
    "Warm Light": {
        "name": "Noãn Quang",
        "summary": "Khi thi triển hộ thuẫn, hồi phục 1% khí huyết tối đa.",
    },
    "Judgement": {
        "name": "Phán Quyết",
        "summary": "Nhận L5 +6 mỗi chú thuật đã tự thanh tẩy trong trận này (tối đa +30), cộng thêm L5 +25 trước kẻ địch đã từng nguyền rủa ngươi.",
    },
    "Sin Revealed by Light": {
        "name": "Quang Chiếu Hiện Tội",
        "summary": "Đòn hệ Quang gây L5 +15 lên kẻ địch đang mang Thi Độc, trạng thái Hỗn Độn hoặc nhãn ma đạo.",
    },
    "No Hiding": {
        "name": "Vô Sở Độn Hình",
        "summary": "Kẻ địch không thể bỏ chạy khỏi ngươi khi đang chịu Lộ Sơ Hở.",
    },
    "Nothing Hides": {
        "name": "Vạn Vật Hiện Hình",
        "summary": "Lộ Sơ Hở từ ngươi không bị giới hạn làm mới và cộng dồn thời gian lên tới 10 nhịp. Đánh đổi: Trong 3 giây đầu, đòn đánh lên mục tiêu chưa có Lộ Sơ Hở không gây sát thương.",
    },
    "Radiance": {
        "name": "Chói Lòa",
        "summary": "Đòn hệ Quang không thể bị né tránh và nhận 10% xuyên hộ thuẫn ở mọi phần đòn. Đánh đổi: Chiêu thức không thể vừa mang hệ Quang vừa mang nguyên tố khác (không chuyển hóa Quang).",
    },
    "The Sun Within": {
        "name": "Nội Nhật",
        "summary": "Quang Hoàn chặn Hỗn Độn ở mức 50% và Thần Hồn ở mức 30% (mức tối đa). Đánh đổi: Đòn đánh của ngươi gây ít hơn 25% sát thương (L2 -25).",
    },
    "Heaven's Mirror": {
        "name": "Thiên Kính",
        "summary": "Mỗi chú thuật kẻ địch đặt lên ngươi cũng được đặt ngược lại lên chúng. Đánh đổi: Ngươi không thể đặt chú thuật nào khác ngoài Lộ Sơ Hở.",
    },

    # === sat (18) ===
    "Killing Intent": {
        "name": "Sát Ý",
        "summary": "Đầu trận, kẻ địch chịu số tầng bất lợi hệ Lôi bằng 1 mỗi 10 tu sĩ ngươi đã giết (tối đa 15).",
    },
    "Glare of Death": {
        "name": "Tử Mục",
        "summary": "Chiêu thức đầu tiên của kẻ địch mỗi trận bị trì hoãn 0.5 giây.",
    },
    "Killer's Name": {
        "name": "Hung Danh",
        "summary": "Kẻ địch thấp hơn ngươi từ hai cảnh giới trở lên có thể bỏ chạy trước khi giao chiến.",
    },
    "Battle Streak": {
        "name": "Liên Chiến Bất Bại",
        "summary": "Mỗi trận thắng liên tiếp ban 1 tầng Liên Thắng (tối đa 20): mỗi tầng tăng L1 +1% sát thương; thua hoặc bỏ chạy sẽ đặt lại.",
    },
    "Warm Blood": {
        "name": "Nhiệt Huyết",
        "summary": "Giao chiến trong cùng tháng với lần thắng gần nhất giúp khởi đầu với thêm 10% linh lực.",
    },
    "Streak Guard": {
        "name": "Thừa Thắng",
        "summary": "Lần thất bại đầu tiên chỉ chia đôi số Liên Thắng thay vì đặt lại về 0.",
    },
    "Death Sentence": {
        "name": "Tử Hình",
        "summary": "Đòn bạo kích lên mục tiêu dưới 30% khí huyết gây thêm +25% sát thương bạo kích.",
    },
    "Smell Weakness": {
        "name": "Khứu Nhược",
        "summary": "Đòn đánh lên mục tiêu dưới 30% khí huyết gây L5 +15.",
    },
    "Clean Kill": {
        "name": "Đoạn Mệnh Gọn Gàng",
        "summary": "Đòn đánh lên mục tiêu dưới 15% khí huyết hồi phục 1% linh lực tối đa.",
    },
    "Mutual Ruin": {
        "name": "Đồng Quy Vu Tận",
        "summary": "Đòn đánh gây L5 +1 mỗi 8% tổng khí huyết tối đa đã mất của cả hai bên trong trận (tối đa +40).",
    },
    "Blood Haze": {
        "name": "Huyết Vụ",
        "summary": "Khi cả hai bên đều dưới 50% khí huyết, lượng hấp huyết của ngươi được nhân đôi.",
    },
    "Asura's Stance": {
        "name": "Tu La Thế",
        "summary": "Khi khí huyết dưới 50%, nhận +15% tốc độ xuất chiêu.",
    },
    "Cold Blood": {
        "name": "Lãnh Huyết",
        "summary": "Mỗi tu sĩ ngươi giết sẽ xóa bỏ 2 điểm tâm ma.",
    },
    "No Nightmares": {
        "name": "Vô Ác Mộng",
        "summary": "Tâm ma nhận từ các sự kiện tàn khốc giảm một nửa.",
    },
    "Calm in Carnage": {
        "name": "Tĩnh Tâm Trong Huyết Hải",
        "summary": "Đòn bạo kích lên mục tiêu dưới 20% khí huyết ban +10 điểm % tỉ lệ bạo kích cho đòn kế tiếp.",
    },
    "A Thousand Deaths Behind You": {
        "name": "Thiên Tử Tại Hậu",
        "summary": "Kết liễu: kẻ địch thường còn từ 12% khí huyết tối đa trở xuống ở bước kiểm tra bại trận sẽ gục ngã ngay lập tức. Đánh đổi: Ngươi hoàn toàn không thể hồi máu hay hấp huyết.",
    },
    "Asura": {
        "name": "A Tu La",
        "summary": "Đồng Quy Vu Tận tăng theo mức L5 +1 mỗi 5% khí huyết đã mất (tối đa +60). Đánh đổi: Khí huyết tối đa giảm 20% và hồi phục bị triệt giảm 100.",
    },
    "Hundred Battles Unbeaten": {
        "name": "Bách Chiến Bất Bại",
        "summary": "Giới hạn Liên Thắng tăng lên 50. Đánh đổi: Mỗi lần thua tiêu hao 1 năm thọ nguyên cho mỗi 10 điểm Liên Thắng bị mất.",
    },

    # === si (19) ===
    "One Thought": {
        "name": "Nhất Niệm",
        "summary": "Chọn một nhãn khi ngộ đạo: đòn đánh mang nhãn đó gây L5 +25; đòn không mang nhãn đó gây L2 -30.",
    },
    "Narrow Mind": {
        "name": "Cố Chấp",
        "summary": "Chiêu thức mang nhãn đã chọn tiêu hao ít hơn 15% linh lực; chiêu thức không mang nhãn đó tốn thêm 25%.",
    },
    "Single-Minded": {
        "name": "Chuyên Tâm Nhất Chí",
        "summary": "Hiệu ứng Phong Chiêu lên nhãn đã chọn chỉ kéo dài một nửa thời gian.",
    },
    "Infatuation": {
        "name": "Si Mê",
        "summary": "Mỗi đòn mang nhãn đã chọn ban 1 tầng Chấp Niệm (tối đa 25, mỗi tầng L5 +2); đánh đòn không mang nhãn sẽ đặt lại Chấp Niệm.",
    },
    "Lingering Obsession": {
        "name": "Chấp Niệm Vấn Vương",
        "summary": "Đòn không mang nhãn đã chọn chỉ chia đôi Chấp Niệm thay vì đặt lại.",
    },
    "Lost in It": {
        "name": "Đắm Chìm",
        "summary": "Khi đạt 25 Chấp Niệm, nhận +10% tốc độ xuất chiêu.",
    },
    "Forget the Self": {
        "name": "Vong Ngã",
        "summary": "Mỗi 1% tăng sát thương chung mà ngươi sở hữu chuyển hóa thành 1.2% cho nhãn đã chọn.",
    },
    "Single Gear": {
        "name": "Chuyên Dụng Pháp Bảo",
        "summary": "Pháp bảo khớp với nhãn đã chọn nhận +15% uy lực pháp bảo.",
    },
    "Careless": {
        "name": "Bất Cố",
        "summary": "Độ bền hộ thuẫn giảm 15%, công kích của nhãn đã chọn tăng +10%.",
    },
    "Madness": {
        "name": "Điên Cuồng",
        "summary": "Đòn đánh gây L5 +1 mỗi 2 điểm tâm ma (tối đa +40); tỉ lệ tẩu hỏa nhập ma khi đột phá tăng +50%.",
    },
    "Embrace It": {
        "name": "Thuận Theo Tâm Ma",
        "summary": "Tâm ma vượt quá nửa giới hạn không còn làm giảm chỉ số chiến đấu của ngươi.",
    },
    "Fevered": {
        "name": "Cuồng Nhiệt",
        "summary": "Khi tâm ma vượt quá một nửa giới hạn, nhận +10% tốc độ xuất chiêu.",
    },
    "Peerless Art": {
        "name": "Tuyệt Thế Nhất Chiêu",
        "summary": "Chọn một chiêu thức: mỗi tu sĩ bị nó đánh bại ban +1 Thông Thạo (tối đa 50, mỗi điểm +1% sát thương và -0.5% tiêu hao).",
    },
    "Practice": {
        "name": "Khổ Luyện",
        "summary": "Thông Thạo của Tuyệt Thế Nhất Chiêu cũng tăng thêm 1 sau mỗi mùa bế quan.",
    },
    "Known Art": {
        "name": "Thuần Thục",
        "summary": "Tuyệt Thế Nhất Chiêu xuất chiêu lần đầu sớm hơn 1 giây.",
    },
    "Master of One Thing, Nothing Else": {
        "name": "Nhất Nghệ Tinh",
        "summary": "Mức cộng của Nhất Niệm tăng lên L5 +50. Đánh đổi: Không thể gắn các chiêu thức không có nhãn đã chọn vào ô chiêu.",
    },
    "Obsession Without End": {
        "name": "Chấp Niệm Vô Tận",
        "summary": "Giới hạn của Si Mê tăng lên 40 Chấp Niệm với L5 +1 mỗi tầng. Đánh đổi: Khí huyết tối đa giảm 25%.",
    },
    "Mad Sage": {
        "name": "Si Cuồng Thánh Giả",
        "summary": "Giới hạn của Điên Cuồng tăng lên +60 và tâm ma không thể gây tẩu hỏa nhập ma trong chiến đấu. Đánh đổi: Tâm ma của ngươi không bao giờ tự tiêu tán.",
    },
    "The Art Is the Man": {
        "name": "Chiêu Tức Thị Nhân",
        "summary": "Giới hạn Thông Thạo của Tuyệt Thế Nhất Chiêu tăng lên 100. Đánh đổi: Chỉ được gắn Tuyệt Thế Nhất Chiêu và các chiêu hộ thuẫn.",
    },

    # === sinh_tu (20) ===
    "Life Overflowing": {
        "name": "Sinh Khí Tràn Đầy",
        "summary": "Lượng hồi phục vượt quá khí huyết tối đa được chuyển thành sát thương hệ Quang lên địch bằng 60% phần dư.",
    },
    "Living Water": {
        "name": "Hoạt Thủy",
        "summary": "Lần hồi phục vượt quá 5% khí huyết tối đa cũng hồi lại 2% linh lực tối đa.",
    },
    "Vigour": {
        "name": "Sinh Lực Dồi Dào",
        "summary": "Khi khí huyết trên 80%, nhận +10% hiệu quả hồi phục.",
    },
    "Withering Hand": {
        "name": "Khô Vinh Thủ",
        "summary": "Đòn Hỗn Độn gắn Khô Héo; mỗi nhịp kẻ địch đang Khô Héo được hồi máu, gắn thêm 3 tầng Độc trong 6 nhịp.",
    },
    "Death's Patience": {
        "name": "Tử Thần Nhẫn Nại",
        "summary": "Hiệu ứng Khô Héo do ngươi gắn kéo dài thêm 2 nhịp.",
    },
    "Last Breath": {
        "name": "Hơi Thở Cuối",
        "summary": "Kẻ địch mang Khô Héo dưới 30% khí huyết bị triệt giảm 100 hồi phục.",
    },
    "Walk the Threshold": {
        "name": "Đạp Ngưỡng Sinh Tử",
        "summary": "Mỗi trận một lần kháng cự Gục Ngã ở mức 1 khí huyết và né mọi đòn trong 1 giây; mỗi lần vượt ngưỡng ban +1% khí huyết tối đa vĩnh viễn (tối đa +10%).",
    },
    "Last Act": {
        "name": "Đoạn Hồn Nhất Kích",
        "summary": "Tại khoảnh khắc kháng cự Gục Ngã, chiêu thức sẵn sàng kế tiếp lập tức xuất ra với L5 +40.",
    },
    "Near Death": {
        "name": "Cận Tử",
        "summary": "Khi khí huyết dưới 20%, hiệu quả hồi phục nhận vào tăng 50%.",
    },
    "Corpse Qi": {
        "name": "Thi Khí",
        "summary": "Đòn bạo kích Hỗn Độn gắn Thi Độc (phí duy trì 1%), và mỗi nhịp ngươi hồi lượng máu bằng 50% lượng Thi Độc đã rút.",
    },
    "Rot Spreads": {
        "name": "Thi Độc Lan Tràn",
        "summary": "Khi kẻ địch đang mang Thi Độc của ngươi, đòn Hỗn Độn gắn thêm 2 tầng Độc trong 4 nhịp.",
    },
    "Grave Wind": {
        "name": "Âm Phong",
        "summary": "Thi Độc do ngươi gắn cũng gây thêm 5 tầng Ngưng Trệ mỗi 3 nhịp.",
    },
    "Undying Spring": {
        "name": "Trường Xuân Bất Tử",
        "summary": "Tốc độ hồi phục khí huyết tăng thêm 2% mỗi 10 năm thọ nguyên còn lại (tối đa +30%).",
    },
    "Bank the Years": {
        "name": "Tích Niên",
        "summary": "Chi phí thọ nguyên từ các Hiệu Ứng giảm 30%.",
    },
    "Ageless": {
        "name": "Bất Lão",
        "summary": "Chỉ số của ngươi không bị suy giảm do tuổi già cho đến 10% cuối cùng của thọ nguyên.",
    },
    "Crossing the Line Both Ways": {
        "name": "Nghịch Chuyển Sinh Tử",
        "summary": "Khi kẻ địch chịu Khô Héo của ngươi, mọi lượng hồi máu nó nhận đều chuyển thành sát thương Hỗn Độn lên chính nó. Đánh đổi: Ngươi không thể hồi máu từ bất kỳ nguồn nào ngoài hồi phục tự nhiên.",
    },
    "The Living Wound": {
        "name": "Sinh Thương",
        "summary": "Sinh Khí Tràn Đầy gây sát thương bằng 100% lượng hồi phục dư. Đánh đổi: Đòn đánh trực tiếp của ngươi gây ít hơn 40% sát thương (L2 -40).",
    },
    "Thrice-Crossed": {
        "name": "Tam Độ Sinh Tử",
        "summary": "Đạp Ngưỡng Sinh Tử có thể kháng cự Gục Ngã hai lần mỗi trận. Đánh đổi: Khí huyết tối đa giảm 35%.",
    },
    "Corpse Lord": {
        "name": "Thi Vương",
        "summary": "Có thể duy trì 2 tầng Thi Độc trên cùng mục tiêu, mỗi tầng tính phí riêng. Đánh đổi: Không thể gắn Độc bằng đòn đánh.",
    },
    "Ten Thousand Years": {
        "name": "Vạn Tuế",
        "summary": "Trường Xuân Bất Tử tính mỗi 5 năm thọ nguyên còn lại (tối đa +50%). Đánh đổi: Mỗi lần thử đột phá đều tiêu hao thêm 2% thọ nguyên, bất kể thành bại.",
    },

    # === su (17) ===
    "Take Pupils": {
        "name": "Thu Đồ Đệ",
        "summary": "Nhận tối đa 3 đệ tử NPC; mỗi đệ tử tăng +2% ngộ tính và thực hiện các nhiệm vụ theo mùa.",
    },
    "Good Teacher": {
        "name": "Minh Sư",
        "summary": "Đệ tử của ngươi học tập nhanh hơn 25%.",
    },
    "Pupil's Report": {
        "name": "Đệ Tử Bẩm Báo",
        "summary": "Mỗi đệ tử mang về một tin đồn mỗi mùa.",
    },
    "Teaching Is Learning": {
        "name": "Giáo Học Tương Trưởng",
        "summary": "Một mùa dành để giảng đạo ban 60% tiến độ bế quan, +1% thông thạo công pháp mỗi đệ tử (tối đa +5%), và +1 ngộ tính (tối đa +5).",
    },
    "Explain It": {
        "name": "Giảng Giải Tường Tận",
        "summary": "Thông thạo công pháp +5%.",
    },
    "Question from a Pupil": {
        "name": "Đệ Tử Thỉnh Giáo",
        "summary": "Mỗi năm một lần, câu hỏi của đệ tử giúp ngươi đạt trạng thái Thanh Minh.",
    },
    "Lineage of Arts": {
        "name": "Đạo Mạch Tương Thừa",
        "summary": "Mỗi công pháp đã truyền dạy cho đệ tử giúp chiêu thức của nó gây +8% sát thương trong tay ngươi (tối đa +24%).",
    },
    "Faithful Copy": {
        "name": "Chân Bổn",
        "summary": "Công pháp do ngươi truyền dạy tốn ít hơn 25% giá của bí tịch.",
    },
    "School Name": {
        "name": "Môn Phái Hữu Danh",
        "summary": "Đạo mạch của ngươi trở thành sự kiện trong Cơ sở dữ liệu Thế giới; NPC cùng đạo mạch sẽ thân thiện với ngươi.",
    },
    "Guide the Breakthrough": {
        "name": "Chỉ Điểm Đột Phá",
        "summary": "Giúp NPC đột phá giúp tăng tỉ lệ thành công của họ và ban cho ngươi 2 điểm kỹ năng khi thành công (mỗi cảnh giới một lần).",
    },
    "A Word in Time": {
        "name": "Kịp Thời Điểm Hóa",
        "summary": "Giúp đỡ NPC giúp xóa bỏ 3 điểm tâm ma.",
    },
    "Grateful Student": {
        "name": "Ân Trọng Như Sơn",
        "summary": "NPC được ngươi chỉ điểm sẽ mang ơn ngươi.",
    },
    "Pass the Lamp": {
        "name": "Truyền Đăng",
        "summary": "Khi qua đời, một đệ tử được chọn sẽ kế thừa một công pháp và một pháp bảo cho người kế nhiệm của ngươi.",
    },
    "Will": {
        "name": "Di Chúc",
        "summary": "Ngươi có thể lập di chúc để phân bổ tài sản của mình.",
    },
    "Remembered Master": {
        "name": "Danh Sư Lưu Phương",
        "summary": "Danh vọng của ngươi không bị suy giảm sau mốc 50.",
    },
    "The Student Surpasses You": {
        "name": "Thanh Xuất Vu Lam",
        "summary": "Số đệ tử tối đa tăng lên 6, và mỗi đệ tử ban +3% ngộ tính. Đánh đổi: Tiến độ bế quan giảm 20%.",
    },
    "Founder of a School": {
        "name": "Khai Tông Lập Phái",
        "summary": "Đạo Mạch Tương Thừa ban +15% mỗi công pháp đã dạy và ngươi có thể lập tiểu môn phái. Đánh đổi: Ngươi không thể gia nhập môn phái khác.",
    },

    # === thau (18) ===
    "Pick the Treasure": {
        "name": "Tầm Bảo Thủ",
        "summary": "Chiến thắng tu sĩ cho thêm một lượt rơi vật phẩm từ trang bị họ mang theo.",
    },
    "Pickpocket": {
        "name": "Diệu Thủ Không Không",
        "summary": "Mỗi mùa một lần, trộm linh thạch tại trấn (có nguy cơ kết oán).",
    },
    "Appraise the Mark": {
        "name": "Nhìn Thấu Hành Trang",
        "summary": "Xem trước vật phẩm kẻ địch mang theo trước khi giao chiến.",
    },
    "Steal Qi": {
        "name": "Thâu Khí",
        "summary": "Mỗi nhịp một lần, đòn đánh cướp 2 tầng tăng ích của địch (hoặc gắn 1 Loạn Khí nếu địch không có).",
    },
    "Quick Siphon": {
        "name": "Tốc Hấp",
        "summary": "Lần cướp đầu tiên mỗi trận lấy 5 tầng tăng ích thay vì 2.",
    },
    "Waterlogged Mark": {
        "name": "Ấn Ký Khô Kiệt",
        "summary": "Gây L5 +15 lên kẻ địch đang ở mức 0 linh lực.",
    },
    "Steal the Art": {
        "name": "Thâu Chiêu",
        "summary": "Các ô chiêu trống của ngươi sao chép chiêu thức không phải hộ thuẫn mà địch vừa xuất gần nhất với 70% sát thương.",
    },
    "Quick Study": {
        "name": "Ngộ Nhanh",
        "summary": "Chiêu thức đánh cắp được xuất lần đầu với một nửa thời gian hồi chiêu.",
    },
    "Keep the Best": {
        "name": "Giữ Lại Tinh Hoa",
        "summary": "Mỗi trận một lần, khóa một chiêu thức đã đánh cắp để không bị thay thế.",
    },
    "Faster than the Eye": {
        "name": "Nhanh Hơn Nhãn Lực",
        "summary": "Chắc chắn né tránh đòn đánh đầu tiên của địch mỗi trận, và lần cướp đầu tiên ban +10% tốc độ xuất chiêu trong 5 giây.",
    },
    "Snatch": {
        "name": "Đoạt Thủ",
        "summary": "Chiêu thức nhanh của ngươi tiêu hao ít hơn 15% linh lực.",
    },
    "Quick Exit": {
        "name": "Thoát Thân Nhanh",
        "summary": "Sau khi cướp được 20 tầng tăng ích trong trận, nhận +25% tỉ lệ bỏ chạy.",
    },
    "Vanish": {
        "name": "Độn Ảnh Vô Tung",
        "summary": "Chiêu thức bỏ chạy chắc chắn thành công nếu ngươi đã cướp từ 30 tầng tăng ích trở lên hoặc đã xuất chiêu đánh cắp trong trận này.",
    },
    "No Trace": {
        "name": "Vô Tích",
        "summary": "Trận đấu ngươi bỏ chạy không để lại oán thù trong Cơ sở dữ liệu Thế giới.",
    },
    "Cover Story": {
        "name": "Ngụy Trang",
        "summary": "Lính canh thành trấn giảm 50% mức nghi ngờ đối với ngươi.",
    },
    "Whatever They Have Is Yours": {
        "name": "Của Người Là Của Ta",
        "summary": "Thâu Khí cướp 5 tầng tăng ích mỗi đòn đánh. Đánh đổi: Ngươi không thể nhận tầng tăng ích bằng cách nào khác ngoài việc cướp.",
    },
    "The Thousand-Art Thief": {
        "name": "Thiên Chiêu Đạo Tặc",
        "summary": "Chiêu thức đánh cắp gây 100% sát thương và miễn tiêu hao tới mức 20% linh lực tối đa mỗi bản sao. Đánh đổi: Ngươi chỉ được gắn tối đa 1 chiêu thức của riêng mình.",
    },
    "Wondrous Hand": {
        "name": "Thần Thủ",
        "summary": "Tầm Bảo Thủ cho thêm 2 lượt rơi vật phẩm. Đánh đổi: Mọi vụ trộm ngoài thế giới đều có xác suất bị phát hiện.",
    },

    # === thien (18) ===
    "Sit Still": {
        "name": "Tĩnh Tọa",
        "summary": "Mỗi mùa bế quan trọn vẹn ban 1 điểm Tĩnh Tâm (tối đa 3); tiêu hao trước trận để nhận +15% hồi phục linh lực.",
    },
    "Calm Breath": {
        "name": "Điều Tức",
        "summary": "Bế quan bị gián đoạn bởi sự kiện không bị mất tiến độ.",
    },
    "Sitting Fight": {
        "name": "Tọa Chiến",
        "summary": "Trong chiến đấu, khi không bị đánh trúng trong 3 giây, hồi phục của ngươi tăng +30%.",
    },
    "Form Is Emptiness": {
        "name": "Sắc Tức Thị Không",
        "summary": "Chú thuật đầu tiên mỗi chiêu thức của địch đặt lên ngươi sẽ thất bại, và số tầng bất lợi đặt lên ngươi giảm 20%.",
    },
    "Let It Pass": {
        "name": "Tùy Duyên Hóa Giải",
        "summary": "Các lô bất lợi đặt lên ngươi ngắn hơn 1 nhịp.",
    },
    "Empty Hand Calm": {
        "name": "Không Thủ Tĩnh Tâm",
        "summary": "Khi không gắn chiêu thức gây sát thương nào, nhận +20% kháng tất cả.",
    },
    "Vows": {
        "name": "Phát Nguyện",
        "summary": "Lập tối đa 3 Lời Thề trước trận cấm một phần trang bị/chiêu thức; mỗi Lời Thề giữ trọn ban L5 +10 và +4% kháng tất cả.",
    },
    "Easy Vow": {
        "name": "Khinh Thệ",
        "summary": "Lời Thề đầu tiên của ngươi cho thêm +50% phần thưởng.",
    },
    "Vow of Silence": {
        "name": "Cấm Ngôn Thệ",
        "summary": "Lời Thề phụ (Không Chú Thuật): khi giữ trọn, Phong Chiêu trên ngươi kéo dài ít hơn 1 nhịp.",
    },
    "Diamond Body": {
        "name": "Kim Cương Bất Hoại",
        "summary": "Hộ thể cương khí không bị Thiêu Đốt bào mòn và chặn sát thương Hỗn Độn ở mức 30%.",
    },
    "Immovable Seat": {
        "name": "Bất Động Tòa",
        "summary": "Hiệu ứng đẩy lùi thanh thời gian lên ngươi vô hiệu.",
    },
    "Diamond Mind": {
        "name": "Kim Cương Tâm",
        "summary": "Khi hộ thể cương khí còn hiệu lực, chú thuật trên ngươi kéo dài ít hơn 1 nhịp.",
    },
    "Sudden Insight": {
        "name": "Đốn Ngộ",
        "summary": "Mỗi mùa bế quan thứ 8 mang lại một lần Đốn Ngộ: tăng miễn phí một tầng công pháp.",
    },
    "Ready Mind": {
        "name": "Tâm Cảnh Sẵn Sàng",
        "summary": "Bộ đếm Đốn Ngộ của ngươi khởi đầu ở mức 4.",
    },
    "Insight in Battle": {
        "name": "Chiến Trung Đốn Ngộ",
        "summary": "Chiến thắng một trận khi đang giữ 3 Lời Thề cộng 1 vào bộ đếm Đốn Ngộ.",
    },
    "The Mind Does Not Move": {
        "name": "Bất Động Tâm",
        "summary": "Mỗi Lời Thề ban L5 +14 và ngươi có thể lập tối đa 4 Lời Thề. Đánh đổi: Mỗi trận phá Lời Thề tiêu tốn 20 tâm ma.",
    },
    "Diamond Never Breaks": {
        "name": "Kim Cương Vĩnh Cố",
        "summary": "Kim Cương Bất Hoại chặn Hỗn Độn ở mức 50% (mức tối đa). Đánh đổi: Tốc độ xuất chiêu của ngươi giảm 25%.",
    },
    "Bright Heart": {
        "name": "Minh Tâm",
        "summary": "Khi khí huyết trên 80%, mọi chú thuật đặt lên ngươi bị giảm một nửa thời gian (tối thiểu 1 nhịp). Đánh đổi: Khí huyết tối đa giảm 15%.",
    },

    # === thuong (19) ===
    "Through the Ward": {
        "name": "Xuyên Thuẫn",
        "summary": "25% mỗi đòn thương bỏ qua hộ thuẫn (xuyên hộ thuẫn 25%).",
    },
    "Find the Seam": {
        "name": "Tìm Sơ Hở",
        "summary": "Đòn bạo kích bằng thương gắn Phá Giáp.",
    },
    "Bore In": {
        "name": "Đâm Sâu",
        "summary": "Các đòn thương liên tiếp bỏ qua thêm 3 điểm kháng mỗi đòn (tối đa 15).",
    },
    "First Strike": {
        "name": "Tiên Phát Chế Nhân",
        "summary": "Chiêu thức thương xuất chiêu lần đầu sau 40% thời gian hồi chiêu (tốc độ mở màn +150%).",
    },
    "Keep Them Out": {
        "name": "Áp Chế Tầm Xa",
        "summary": "Cho đến khi kẻ địch xuất chiêu đầu tiên, đòn đánh của ngươi gây L5 +20.",
    },
    "Measured Distance": {
        "name": "Đo Lường Khoảng Cách",
        "summary": "Chiêu thức thương của ngươi không thể bị né tránh trong 5 giây đầu.",
    },
    "Break the Army": {
        "name": "Phá Quân",
        "summary": "Đòn thương đầu tiên gây L5 +1 cho mỗi 2% hộ thuẫn của địch tính theo tỉ lệ khí huyết tối đa (tối đa +50).",
    },
    "Run-Up": {
        "name": "Xung Phong",
        "summary": "Mỗi đòn thương trong 10 giây đầu giúp đòn kế tiếp gây L5 +5 (tối đa +25).",
    },
    "Trample": {
        "name": "Chà Đạp",
        "summary": "Đòn thương trong 10 giây đầu gắn 3 tầng bất lợi hệ Thổ trong 6 nhịp.",
    },
    "Spear Wall": {
        "name": "Thương Tường",
        "summary": "Khi một đòn mang nhãn nhanh đánh trúng ngươi, phản đâm bằng một đòn kích hoạt thương (hệ số 0.45, tối đa mỗi 0.5 giây một lần).",
    },
    "Set Against the Charge": {
        "name": "Nghênh Xung",
        "summary": "Đòn đánh đầu tiên của kẻ địch mỗi trận gặp chỉ số đỡ đòn của ngươi +30.",
    },
    "Pin": {
        "name": "Đinh Trụ",
        "summary": "Đòn phản đâm của ngươi gắn Phong Chiêu lên các chiêu thức nhanh trong 1 nhịp (tối đa mỗi 6 giây một lần).",
    },
    "Dragon Combo": {
        "name": "Du Long Liên Kích",
        "summary": "Xuất chiêu trong vòng 3 giây sau chiêu trước tích 1 tầng Rồng (tối đa 6); chiêu ở ô cuối cùng tiêu hao chúng để gây L5 +8 mỗi tầng.",
    },
    "Dragon Turns": {
        "name": "Long Hồi",
        "summary": "Tầng Rồng giảm dần 1 mỗi nhịp thay vì mất hết sau 3 giây.",
    },
    "Dragon Breath": {
        "name": "Long Tức",
        "summary": "Khi đạt 6 tầng Rồng, chiêu thức kế tiếp của ngươi không tốn linh lực.",
    },
    "The Point Goes Through": {
        "name": "Mũi Thương Xuyên Thấu",
        "summary": "Xuyên Thuẫn bỏ qua 50% hộ thuẫn. Đánh đổi: Đòn thương của ngươi không thể bạo kích.",
    },
    "Army-Breaker": {
        "name": "Đại Phá Quân",
        "summary": "Phá Quân áp dụng cho mọi đòn thương khi hộ thuẫn của địch vượt quá 20% khí huyết tối đa của nó. Đánh đổi: Đòn thương lên kẻ địch không có hộ thuẫn gây ít hơn 30% sát thương (L2 -30).",
    },
    "Nine Dragons": {
        "name": "Cửu Long",
        "summary": "Giới hạn của Du Long Liên Kích tăng lên 12. Đánh đổi: Phải gắn ít nhất 4 chiêu thức, nếu không sẽ không thể tích tầng Rồng.",
    },
    "Unbroken Line": {
        "name": "Trận Tuyến Bất Đoạn",
        "summary": "Thương Tường kích hoạt trên mọi đòn đánh trúng ngươi, không chỉ đòn nhanh. Đánh đổi: Thời gian hồi chiêu thức của ngươi dài hơn 25%.",
    },

    # === tinh (19) ===
    "Array in the Sky": {
        "name": "Thiên Trận",
        "summary": "Một trận pháp đã bày đi theo ngươi như thiên địa trận: 100% ở trận dự liệu trước, 70% khi phục kích, 50% khi bất ngờ.",
    },
    "Starlit Ground": {
        "name": "Tinh Chiếu Địa",
        "summary": "Trận pháp của ngươi ban L4 +5 vào ban đêm.",
    },
    "Shifting Stars": {
        "name": "Di Tinh",
        "summary": "Trận pháp của ngươi tốn ít hơn 20% chi phí duy trì.",
    },
    "Starlight Sees All": {
        "name": "Tinh Quang Chiếu Thấu",
        "summary": "Mỗi 1 điểm % né tránh của địch ban cho ngươi +1 điểm % chính xác và +0.5 điểm % tỉ lệ bạo kích trước nó.",
    },
    "Star Glint": {
        "name": "Tinh Mang",
        "summary": "Đòn bạo kích hệ Quang gắn Lộ Sơ Hở trong 1 nhịp.",
    },
    "Distant Light": {
        "name": "Viễn Quang",
        "summary": "Đòn hệ Quang bỏ qua 10 điểm kháng đối với kẻ địch vừa né được đòn của ngươi.",
    },
    "A Thousand Li in a Step": {
        "name": "Súc Địa Thành Thốn",
        "summary": "Di chuyển giữa các địa điểm đã biết chỉ tốn một nửa thời gian; trong chiến đấu, chiêu thức đầu tiên xuất ra ở mức 50% hồi chiêu.",
    },
    "Night Travel": {
        "name": "Dạ Hành",
        "summary": "Di chuyển vào ban đêm nhanh hơn 25%.",
    },
    "Star Gate": {
        "name": "Tinh Môn",
        "summary": "Mỗi năm một lần, di chuyển tới bất kỳ địa điểm nào đã từng đến chỉ trong một ngày.",
    },
    "The Dipper Guides": {
        "name": "Bắc Đẩu Chỉ Lộ",
        "summary": "Mỗi mùa một lần, xem trước lựa chọn sự kiện nào dẫn đến cơ duyên.",
    },
    "Lucky Star": {
        "name": "Cát Tinh",
        "summary": "Khí vận của ngươi dịch chuyển kết quả tung bạo kích nhiều hơn 50%.",
    },
    "Star-Crossed": {
        "name": "Tinh Mệnh Tương Khắc",
        "summary": "Kẻ địch có khí vận thấp hơn chịu -5 điểm % tỉ lệ bạo kích khi đánh ngươi.",
    },
    "Falling Stars": {
        "name": "Lưu Tinh Trụy Lạc",
        "summary": "Mỗi đòn chiêu thức cộng 1 Tinh Tú (tối đa 7); khi đủ 7, giáng một đòn kích hoạt thiên thạch Quang/Lực (hệ số 1.2) và đặt lại.",
    },
    "Wish on a Star": {
        "name": "Hứa Nguyện Tinh Thần",
        "summary": "Mỗi thiên thạch hồi phục 4% linh lực tối đa.",
    },
    "Starfall Crater": {
        "name": "Hố Thiên Thạch",
        "summary": "Thiên thạch gắn Phá Giáp.",
    },
    "The Sky Is Your Array": {
        "name": "Thương Khung Vi Trận",
        "summary": "Thiên Trận mang theo 2 trận pháp vào mọi trận chiến. Đánh đổi: Không thể bày trận trên mặt đất trong trận dự liệu trước.",
    },
    "River of Stars": {
        "name": "Tinh Hà",
        "summary": "Lưu Tinh Trụy Lạc giáng thiên thạch mỗi 5 Tinh Tú thay vì 7. Đánh đổi: Đòn đánh không phải thiên thạch gây ít hơn 25% sát thương (L2 -25).",
    },
    "Seven Stars Aligned": {
        "name": "Thất Tinh Liên Châu",
        "summary": "Nhận +1 điểm % tỉ lệ bạo kích mỗi Tinh Tú đang giữ (tối đa +7), và đòn bạo kích cộng 2 Tinh Tú. Đánh đổi: Khí huyết tối đa giảm 20%.",
    },
    "Starlit Eye": {
        "name": "Tinh Nhãn",
        "summary": "Tinh Quang Chiếu Thấu ban +1 điểm % tỉ lệ bạo kích cho mỗi 1 điểm % né tránh của địch. Đánh đổi: Không có chính xác dư vượt quá né tránh của địch, và sát thương bạo kích -20%.",
    },

    # === tran_seal (19) ===
    "Keep Them Silent": {
        "name": "Cấm Thanh Liên Tục",
        "summary": "Phong Chiêu do ngươi gắn không có thời gian khóa tái áp dụng khi được thi triển lại bởi chiêu thức khác.",
    },
    "Name the Silence": {
        "name": "Chỉ Danh Phong Ấn",
        "summary": "Phong Chiêu do ngươi gắn nhắm vào nhãn được kẻ địch gắn nhiều nhất.",
    },
    "Muffled": {
        "name": "Ách Thanh",
        "summary": "Khi kẻ địch đang chịu Phong Chiêu của ngươi, đòn đánh gây L5 +10.",
    },
    "Sealed Qi": {
        "name": "Phong Khí",
        "summary": "Đòn hệ Lực gắn Phong Khí (3 nhịp): chiêu thức tốn trên 8% linh lực tối đa của địch chỉ phát động với nửa tiêu hao và nửa uy lực.",
    },
    "Close the Points": {
        "name": "Điểm Huyệt Phong Mạch",
        "summary": "Đòn bạo kích hệ Lực gắn 3 tầng Ngưng Trệ.",
    },
    "Backed Up": {
        "name": "Khí Tắc",
        "summary": "Khi Phong Khí còn hiệu lực, hồi phục linh lực của địch bị triệt giảm 50.",
    },
    "Bind the Beast": {
        "name": "Trấn Thú",
        "summary": "Yêu thú bị đánh bại khi đang mang chú thuật của ngươi có thể được khế ước làm linh thú đồng hành mà không cần tung kiểm tra thuần phục (mỗi mùa một lần).",
    },
    "Beast Fears the Seal": {
        "name": "Thú Úy Trấn Ấn",
        "summary": "Yêu thú gây ít hơn 10% sát thương lên ngươi.",
    },
    "Muzzled Companion": {
        "name": "Khóa Mõm Linh Thú",
        "summary": "Nhận ít hơn 30% sát thương từ linh thú đồng hành của địch khi chủ nhân nó đang mang chú thuật của ngươi.",
    },
    "No Escape": {
        "name": "Vô Lộ Khả Đào",
        "summary": "Kẻ địch không thể bỏ chạy khỏi ngươi (lượt kiểm tra bỏ chạy của chúng bị bỏ qua).",
    },
    "Walls Close In": {
        "name": "Tứ Bích Hợp Vây",
        "summary": "Mỗi 10 giây gắn Dồn Góc (-2 điểm % né tránh mỗi tầng, tối đa 5).",
    },
    "Solitary": {
        "name": "Cô Lập",
        "summary": "Kẻ địch không có linh thú đồng hành chịu L5 +10 từ đòn hệ Lực của ngươi.",
    },
    "Break the Seal": {
        "name": "Phá Ấn",
        "summary": "Đầu trận, chiêu thức của ngươi bị phong ấn trong 6 giây, tích trữ L5 +8 mỗi giây (tối đa +48) chia đều cho 3 đòn chiêu thức đầu tiên.",
    },
    "Sealed Defence": {
        "name": "Phong Ấn Hộ Thân",
        "summary": "Trong khi chiêu thức bị phong ấn, sát thương ngươi phải chịu bị triệt giảm 33.",
    },
    "Controlled Release": {
        "name": "Khống Chế Giải Ấn",
        "summary": "Phá Ấn trải đều lên 5 đòn chiêu thức thay vì 3 và tích trữ thêm +20%.",
    },
    "Nothing Moves without Leave": {
        "name": "Vô Lệnh Bất Động",
        "summary": "Thời gian khóa tái áp dụng chú thuật của ngươi bằng 0. Đánh đổi: Ngươi chỉ có thể duy trì tối đa 2 chú thuật trên một mục tiêu.",
    },
    "Suppressing Heaven": {
        "name": "Trấn Thiên",
        "summary": "Ngưỡng của Phong Khí siết xuống 5% và cũng giới hạn mức tiêu hao duy trì hộ thuẫn của địch. Đánh đổi: Chiêu thức của ngươi tốn thêm 25% linh lực.",
    },
    "Heaven Prison": {
        "name": "Thiên Lao",
        "summary": "Kẻ địch không thể bỏ chạy, dùng phù lục hoặc uống đan dược khi đấu với ngươi. Đánh đổi: Ngươi cũng không thể bỏ chạy, dùng phù lục hoặc uống đan dược.",
    },
    "Thousand-Year Seal": {
        "name": "Thiên Niên Phong Ấn",
        "summary": "Phá Ấn có thể giữ tối đa tới 15 giây (tối đa +100). Đánh đổi: Ngươi chịu thêm 25% sát thương trong thời gian bị phong ấn.",
    },

    # === tu_thoi (19) ===
    "Spring Awakening": {
        "name": "Xuân Sinh",
        "summary": "Vào mùa Xuân, nhân đôi hồi phục khí huyết trong trận và +25% tốc độ sinh trưởng dược thảo; ngoài mùa Xuân, +10% hiệu quả hồi phục.",
    },
    "First Green": {
        "name": "Sơ Xuân Tân Lục",
        "summary": "Vào mùa Xuân, mở đầu mỗi trận với 10 tầng tăng ích hệ Mộc trong 10 nhịp.",
    },
    "Spring Thaw": {
        "name": "Xuân Giải Băng Tiêu",
        "summary": "Vào mùa Xuân, tầng Băng trên ngươi hết hạn nhanh gấp đôi.",
    },
    "Summer Fury": {
        "name": "Hạ Liệt",
        "summary": "Vào mùa Hạ, đòn đánh gây L5 +30; ngoài mùa Hạ, chiêu thức đầu tiên mỗi trận gây L5 +20.",
    },
    "Heat Wave": {
        "name": "Nhiệt Lãng",
        "summary": "Vào mùa Hạ, các lô Thiêu Đốt của ngươi kéo dài thêm 1 nhịp.",
    },
    "Short Nights": {
        "name": "Đêm Ngắn Ngày Dài",
        "summary": "Vào mùa Hạ, tốc độ xuất chiêu của ngươi tăng +10%.",
    },
    "Autumn's Killing Qi": {
        "name": "Thu Sát Chi Khí",
        "summary": "Vào mùa Thu, đòn đánh lên mục tiêu dưới 35% khí huyết gây L5 +40 và cho +1 lượt rơi nguyên liệu; ngoài mùa Thu, L5 +15.",
    },
    "Reaping": {
        "name": "Thu Hoạch",
        "summary": "Dược thảo thu hái vào mùa Thu nhận +1 xác suất tăng bậc phẩm chất.",
    },
    "Bare Branches": {
        "name": "Lá Rụng Cành Trơ",
        "summary": "Vào mùa Thu, đòn đánh gỡ 1 tầng tăng ích của địch (mỗi nhịp một lần).",
    },
    "Winter Stillness": {
        "name": "Đông Tàng",
        "summary": "Vào mùa Đông, tiến độ bế quan +10% và sát thương nhận vào trong trận triệt giảm 15%; ngoài mùa Đông, triệt giảm 5%.",
    },
    "Frozen Ground": {
        "name": "Đóng Băng Mặt Đất",
        "summary": "Vào mùa Đông, đòn hệ Hàn gắn thêm 1 tầng Băng trong 6 nhịp.",
    },
    "Store for Winter": {
        "name": "Tích Trữ Qua Đông",
        "summary": "Đan dược luyện vào mùa Thu có hiệu lực mạnh hơn 10% vào mùa Đông.",
    },
    "Every Season Counts": {
        "name": "Tuế Nguyệt Tích Lũy",
        "summary": "Mỗi mùa đã sống khi mang Đạo này ban +0.1% công kích và khí huyết tối đa (tối đa +8%).",
    },
    "Season's Turn": {
        "name": "Chuyển Mùa",
        "summary": "Trong tháng đầu tiên của mỗi mùa, mở đầu trận đấu với 10 tầng tăng ích theo nguyên tố của mùa đó.",
    },
    "Weather-Wise": {
        "name": "Thức Thời Tiết",
        "summary": "Các sự kiện thời tiết ban cho ngươi thêm một lựa chọn.",
    },
    "Always the Right Season": {
        "name": "Tứ Thời Như Nhất",
        "summary": "Chọn một mùa: các Hiệu Ứng đúng mùa của nhánh đó áp dụng quanh năm (nửa uy lực khi trái mùa). Đánh đổi: Hiệu Ứng của ba nhánh mùa còn lại không bao giờ áp dụng.",
    },
    "Endless Summer": {
        "name": "Trường Hạ Vô Tận",
        "summary": "Phần thưởng đúng mùa của Hạ Liệt áp dụng cả vào mùa Xuân và mùa Thu. Đánh đổi: Ngoài các mùa đó Hạ Liệt không có tác dụng, và hồi phục của ngươi giảm 25% quanh năm.",
    },
    "The Long Winter": {
        "name": "Trường Đông",
        "summary": "Đông Tàng áp dụng cả vào mùa Thu và mùa Đông với mức triệt giảm 25%. Đánh đổi: Hồi phục của ngươi giảm 25% trong mọi mùa.",
    },
    "Wheel of the Year": {
        "name": "Tuế Luân",
        "summary": "Tuế Nguyệt Tích Lũy không có giới hạn và tính gấp đôi khi bế quan. Đánh đổi: Mỗi lần đột phá thất bại mất 4 mùa trong bộ đếm của nó.",
    },
}


L10N_EN_EFFECTS: dict[str, dict[str, str]] = {
    # === phong_nguyet (18) ===
    "Wind Carries Petals": {
        "name": "Wind Carries Petals",
        "summary": "Each art you fire gives your next heal +10% (cap +50%), and each heal gives your next art +5% art speed (cap +25%).",
    },
    "Light Breeze": {
        "name": "Light Breeze",
        "summary": "+5% art speed while above 70% health.",
    },
    "Wind Beauty": {
        "name": "Wind Beauty",
        "summary": "+5% art speed; counts as a Beauty for The Four Beauties.",
    },
    "Flowers Bloom on the Crit": {
        "name": "Flowers Bloom on the Crit",
        "summary": "Your crits heal you for 1.5% of max health (once per 0.5 s).",
    },
    "Fragrance": {
        "name": "Fragrance",
        "summary": "Your heals over 3% of max health give +2 pp crit chance for 3 s.",
    },
    "Flower Beauty": {
        "name": "Flower Beauty",
        "summary": "+8% healing; counts as a Beauty for The Four Beauties.",
    },
    "Snow Falls Silently": {
        "name": "Snow Falls Silently",
        "summary": "Your crits deal +1% crit damage per Ice stack on the target (cap +40%).",
    },
    "Cold Clarity": {
        "name": "Cold Clarity",
        "summary": "Heart demon gain from fights is 20% lower.",
    },
    "Snow Beauty": {
        "name": "Snow Beauty",
        "summary": "Your Cold hits apply 1 Ice stack for 6 pulses; counts as a Beauty for The Four Beauties.",
    },
    "Moon-Viewing Strike": {
        "name": "Moon-Viewing Strike",
        "summary": "Your first crit every 5 s deals L5 +40.",
    },
    "Moon Watch": {
        "name": "Moon Watch",
        "summary": "While you have not crit for 3 s, +5 pp crit chance.",
    },
    "Moon Beauty": {
        "name": "Moon Beauty",
        "summary": "+2 pp crit chance; counts as a Beauty for The Four Beauties.",
    },
    "The Four Beauties": {
        "name": "The Four Beauties",
        "summary": "For each Beauty minor you hold, your crits deal L5 +8 (all four: +32) and restore 0.5% max linh lực.",
    },
    "Two Beauties": {
        "name": "Two Beauties",
        "summary": "With 2+ Beauties, +3 pp crit chance.",
    },
    "Four Together": {
        "name": "Four Together",
        "summary": "With all 4 Beauties, crit damage you take is dampened 20%.",
    },
    "Beauty Is the Blade": {
        "name": "Beauty Is the Blade",
        "summary": "Your crit multiplier cap is +0.3 higher while you hold all four Beauties. Closes: Your non-crit hits deal 25% less (L2 -25).",
    },
    "Wind, Flowers, Snow, Moon": {
        "name": "Wind, Flowers, Snow, Moon",
        "summary": "Each Beauty minor you own counts twice for The Four Beauties. Closes: Your heals are 25% weaker and your crit damage -15%.",
    },
    "Flowers on the Crit": {
        "name": "Flowers on the Crit",
        "summary": "Flowers Bloom on the Crit heals 2.5% (once per 0.5 s). Closes: Your max health is 25% lower.",
    },

    # === quang (19) ===
    "Laid Bare": {
        "name": "Laid Bare",
        "summary": "Your Light hits apply Exposed; if already Exposed by you, extend it by 1 pulse (up to 6 pulses).",
    },
    "Lingering Light": {
        "name": "Lingering Light",
        "summary": "Exposed you apply to an already Exposed target lasts 1 pulse longer.",
    },
    "Sunlit": {
        "name": "Sunlit",
        "summary": "Your non-Light hits deal L5 +10 to an Exposed target.",
    },
    "Dispel": {
        "name": "Dispel",
        "summary": "Each Light hit removes 3 enemy buff stacks (once per pulse); gain L5 +1 per stack removed recently (cap +30).",
    },
    "Clean Light": {
        "name": "Clean Light",
        "summary": "Each Light hit you land cleanses 1 debuff stack from you.",
    },
    "Unshadowed": {
        "name": "Unshadowed",
        "summary": "Darkness and blind accuracy penalties on you are halved.",
    },
    "First Light": {
        "name": "First Light",
        "summary": "For the first 6 s of a fight, every hit you land applies Exposed and the foe cannot evade.",
    },
    "Lit Path": {
        "name": "Lit Path",
        "summary": "Your first Light art each fight fires 1 s sooner.",
    },
    "Day Breaks": {
        "name": "Day Breaks",
        "summary": "Your crits in the first 10 s apply Exposed for 1 pulse.",
    },
    "Halo": {
        "name": "Halo",
        "summary": "Your ward shields also stop Chaos at 40% and Soul at 20%, gaining +1% ward strength per hit fully stopped (cap +30%).",
    },
    "Radiant Guard": {
        "name": "Radiant Guard",
        "summary": "When your ward stops a Chaos hit, apply Exposed to the attacker for 1 pulse.",
    },
    "Warm Light": {
        "name": "Warm Light",
        "summary": "Your wards heal you for 1% of max health when cast.",
    },
    "Judgement": {
        "name": "Judgement",
        "summary": "Gain L5 +6 per curse cleansed from yourself this fight (cap +30), plus L5 +25 against a foe that cursed you.",
    },
    "Sin Revealed by Light": {
        "name": "Sin Revealed by Light",
        "summary": "Your Light hits deal L5 +15 to a foe bearing Corpse Rot, Chaos statuses, or a demonic tag.",
    },
    "No Hiding": {
        "name": "No Hiding",
        "summary": "Foes cannot escape from you while Exposed.",
    },
    "Nothing Hides": {
        "name": "Nothing Hides",
        "summary": "Exposed from you has no refresh limit and adds duration up to 10 pulses. Closes: Your hits deal no damage to a target that is not Exposed for the first 3 s.",
    },
    "Radiance": {
        "name": "Radiance",
        "summary": "Your Light hits cannot be evaded and gain 10% bypass_share on every part. Closes: Your arts cannot be Light and another element at once (no Light conversion).",
    },
    "The Sun Within": {
        "name": "The Sun Within",
        "summary": "Your Halo stops Chaos at 50% and Soul at 30% (the caps). Closes: Your hits deal 25% less (L2 -25).",
    },
    "Heaven's Mirror": {
        "name": "Heaven's Mirror",
        "summary": "Each curse a foe places on you is also placed on it. Closes: You cannot place curses other than Exposed.",
    },

    # === sat (18) ===
    "Killing Intent": {
        "name": "Killing Intent",
        "summary": "At fight start, the foe gains Thunder debuff stacks equal to 1 per 10 cultivators killed (cap 15).",
    },
    "Glare of Death": {
        "name": "Glare of Death",
        "summary": "The foe's first art each fight is delayed by 0.5 s.",
    },
    "Killer's Name": {
        "name": "Killer's Name",
        "summary": "Foes two realms below you may flee before the fight.",
    },
    "Battle Streak": {
        "name": "Battle Streak",
        "summary": "Each consecutive fight won grants 1 Streak (cap 20): L1 +1% damage each; a loss or flight resets it.",
    },
    "Warm Blood": {
        "name": "Warm Blood",
        "summary": "A fight in the same month as your last win starts with 10% extra linh lực.",
    },
    "Streak Guard": {
        "name": "Streak Guard",
        "summary": "Your first loss halves your Battle Streak instead of resetting it.",
    },
    "Death Sentence": {
        "name": "Death Sentence",
        "summary": "Your crits on a target below 30% health deal +25% crit damage.",
    },
    "Smell Weakness": {
        "name": "Smell Weakness",
        "summary": "Your hits on a target below 30% health deal L5 +15.",
    },
    "Clean Kill": {
        "name": "Clean Kill",
        "summary": "Your hits on a target below 15% health restore 1% of max linh lực.",
    },
    "Mutual Ruin": {
        "name": "Mutual Ruin",
        "summary": "Your hits deal L5 +1 per 8% of total max health lost by both sides this fight (cap +40).",
    },
    "Blood Haze": {
        "name": "Blood Haze",
        "summary": "When both sides are below 50% health, your leech is doubled.",
    },
    "Asura's Stance": {
        "name": "Asura's Stance",
        "summary": "While below 50% health, gain +15% art speed.",
    },
    "Cold Blood": {
        "name": "Cold Blood",
        "summary": "Each cultivator you kill removes 2 heart demon.",
    },
    "No Nightmares": {
        "name": "No Nightmares",
        "summary": "Heart demon gained from grim events is halved.",
    },
    "Calm in Carnage": {
        "name": "Calm in Carnage",
        "summary": "Your crits on a target below 20% health grant +10 pp crit chance on your next hit.",
    },
    "A Thousand Deaths Behind You": {
        "name": "A Thousand Deaths Behind You",
        "summary": "Cull: a non-boss foe at or below 12% max health at the defeat check goes Down outright. Closes: You cannot heal or leech at all.",
    },
    "Asura": {
        "name": "Asura",
        "summary": "Mutual Ruin scales at L5 +1 per 5% lost (cap +60). Closes: Your max health is 20% lower and your regeneration is dampened by 100.",
    },
    "Hundred Battles Unbeaten": {
        "name": "Hundred Battles Unbeaten",
        "summary": "Battle Streak's cap rises to 50. Closes: A loss costs 1 year of lifespan per 10 Streak lost.",
    },

    # === si (19) ===
    "One Thought": {
        "name": "One Thought",
        "summary": "Choose one tag at the glimpse: hits with it deal L5 +25; hits without it deal L2 -30.",
    },
    "Narrow Mind": {
        "name": "Narrow Mind",
        "summary": "Arts with your chosen tag cost 15% less; arts without it cost 25% more.",
    },
    "Single-Minded": {
        "name": "Single-Minded",
        "summary": "Silence on your chosen tag lasts half as long.",
    },
    "Infatuation": {
        "name": "Infatuation",
        "summary": "Each hit with your chosen tag grants 1 Obsession (cap 25, L5 +2 each); hitting without it resets Obsession.",
    },
    "Lingering Obsession": {
        "name": "Lingering Obsession",
        "summary": "A hit without your chosen tag halves Obsession instead of resetting it.",
    },
    "Lost in It": {
        "name": "Lost in It",
        "summary": "At 25 Obsession, gain +10% art speed.",
    },
    "Forget the Self": {
        "name": "Forget the Self",
        "summary": "Each 1% of unscoped damage bonus you hold converts to 1.2% for your chosen tag.",
    },
    "Single Gear": {
        "name": "Single Gear",
        "summary": "Artifacts matching your chosen tag grant +15% artifact power.",
    },
    "Careless": {
        "name": "Careless",
        "summary": "Your ward strength -15%, your chosen tag attack +10%.",
    },
    "Madness": {
        "name": "Madness",
        "summary": "Your hits deal L5 +1 per 2 heart demon (cap +40); qi deviation chance is +50% at breakthroughs.",
    },
    "Embrace It": {
        "name": "Embrace It",
        "summary": "Heart demon above half its limit no longer lowers your fight stats.",
    },
    "Fevered": {
        "name": "Fevered",
        "summary": "+10% art speed while heart demon is above half.",
    },
    "Peerless Art": {
        "name": "Peerless Art",
        "summary": "Choose one art: each cultivator it defeats grants +1 Mastery (cap 50, +1% damage and -0.5% cost each).",
    },
    "Practice": {
        "name": "Practice",
        "summary": "Peerless Art Mastery also grows by 1 per season of seclusion.",
    },
    "Known Art": {
        "name": "Known Art",
        "summary": "Your Peerless Art's first firing comes 1 s sooner.",
    },
    "Master of One Thing, Nothing Else": {
        "name": "Master of One Thing, Nothing Else",
        "summary": "One Thought's bonus rises to L5 +50. Closes: Your arts without the chosen tag cannot be slotted.",
    },
    "Obsession Without End": {
        "name": "Obsession Without End",
        "summary": "Infatuation's cap rises to 40 Obsession at L5 +1 each. Closes: Your max health is 25% lower.",
    },
    "Mad Sage": {
        "name": "Mad Sage",
        "summary": "Madness's cap rises to +60 and heart demon cannot cause qi deviation in fights. Closes: Your heart demon never decays.",
    },
    "The Art Is the Man": {
        "name": "The Art Is the Man",
        "summary": "Peerless Art's Mastery cap rises to 100. Closes: You may slot only the Peerless Art and wards.",
    },

    # === sinh_tu (20) ===
    "Life Overflowing": {
        "name": "Life Overflowing",
        "summary": "Healing you receive past full health is dealt to the foe as Light damage at 60% of the overflow.",
    },
    "Living Water": {
        "name": "Living Water",
        "summary": "Your heals over 5% of max health also restore 2% of max linh lực.",
    },
    "Vigour": {
        "name": "Vigour",
        "summary": "+10% healing while above 80% health.",
    },
    "Withering Hand": {
        "name": "Withering Hand",
        "summary": "Your Chaos hits apply Withering; each pulse a Withered foe heals, apply 3 Poison stacks for 6 pulses.",
    },
    "Death's Patience": {
        "name": "Death's Patience",
        "summary": "Withering you apply lasts 2 pulses longer.",
    },
    "Last Breath": {
        "name": "Last Breath",
        "summary": "A Withered foe below 30% health has its regeneration dampened by 100.",
    },
    "Walk the Threshold": {
        "name": "Walk the Threshold",
        "summary": "Once per fight refuse Down at 1 health and avoid hits for 1 s; each threshold crossed grants +1% permanent max health (cap +10%).",
    },
    "Last Act": {
        "name": "Last Act",
        "summary": "At the Down step's last act, your next ready art fires at once with L5 +40.",
    },
    "Near Death": {
        "name": "Near Death",
        "summary": "While below 20% health, healing you receive is 50% stronger.",
    },
    "Corpse Qi": {
        "name": "Corpse Qi",
        "summary": "Your Chaos crits apply Corpse Rot (1% standing fee), and each pulse you heal 50% of the health it removed.",
    },
    "Rot Spreads": {
        "name": "Rot Spreads",
        "summary": "While your Corpse Rot is on the foe, your Chaos hits apply 2 Poison stacks for 4 pulses.",
    },
    "Grave Wind": {
        "name": "Grave Wind",
        "summary": "Corpse Rot you apply also applies 5 Stagnation stacks every 3 pulses.",
    },
    "Undying Spring": {
        "name": "Undying Spring",
        "summary": "Your health regeneration increases by 2% per 10 years of remaining lifespan (cap +30%).",
    },
    "Bank the Years": {
        "name": "Bank the Years",
        "summary": "Lifespan costs from Effects are 30% lower.",
    },
    "Ageless": {
        "name": "Ageless",
        "summary": "Your stats do not fall in old age until the last 10% of your lifespan.",
    },
    "Crossing the Line Both Ways": {
        "name": "Crossing the Line Both Ways",
        "summary": "While the foe is Withered by you, healing it receives is dealt to it as Chaos damage instead. Closes: You cannot be healed by any source but regeneration.",
    },
    "The Living Wound": {
        "name": "The Living Wound",
        "summary": "Life Overflowing deals 100% of overflow healing. Closes: Your direct hits deal 40% less (L2 -40).",
    },
    "Thrice-Crossed": {
        "name": "Thrice-Crossed",
        "summary": "Walk the Threshold may refuse Down twice per fight. Closes: Your max health is 35% lower.",
    },
    "Corpse Lord": {
        "name": "Corpse Lord",
        "summary": "You may hold 2 Corpse Rots on a target, each with its own fee. Closes: You cannot apply Poison by hits.",
    },
    "Ten Thousand Years": {
        "name": "Ten Thousand Years",
        "summary": "Undying Spring counts every 5 years of remaining lifespan (cap +50%). Closes: Every breakthrough you attempt costs 2% more lifespan, success or not.",
    },

    # === su (17) ===
    "Take Pupils": {
        "name": "Take Pupils",
        "summary": "Take up to 3 NPC pupils; each gives +2% comprehension and performs seasonal tasks.",
    },
    "Good Teacher": {
        "name": "Good Teacher",
        "summary": "Your pupils learn 25% faster.",
    },
    "Pupil's Report": {
        "name": "Pupil's Report",
        "summary": "Each pupil brings one rumour a season.",
    },
    "Teaching Is Learning": {
        "name": "Teaching Is Learning",
        "summary": "A season spent teaching grants 60% seclusion progress, +1% technique mastery per pupil (cap +5%), and +1 comprehension (cap +5).",
    },
    "Explain It": {
        "name": "Explain It",
        "summary": "Technique mastery +5%.",
    },
    "Question from a Pupil": {
        "name": "Question from a Pupil",
        "summary": "Once a year, a pupil's question grants you Clarity.",
    },
    "Lineage of Arts": {
        "name": "Lineage of Arts",
        "summary": "Each technique taught to a pupil grants its arts +8% damage in your hands (cap +24%).",
    },
    "Faithful Copy": {
        "name": "Faithful Copy",
        "summary": "Techniques you teach cost 25% less of a manual's price.",
    },
    "School Name": {
        "name": "School Name",
        "summary": "Your lineage is a World Database fact; NPCs of your lineage are friendly.",
    },
    "Guide the Breakthrough": {
        "name": "Guide the Breakthrough",
        "summary": "Helping an NPC break through raises its chance and grants you 2 skill points on success (once per realm).",
    },
    "A Word in Time": {
        "name": "A Word in Time",
        "summary": "Helping NPCs removes 3 heart demon.",
    },
    "Grateful Student": {
        "name": "Grateful Student",
        "summary": "Guided NPCs owe you a debt.",
    },
    "Pass the Lamp": {
        "name": "Pass the Lamp",
        "summary": "On death, one pupil inherits a chosen technique and one artifact for your successor.",
    },
    "Will": {
        "name": "Will",
        "summary": "You may write a will to direct your goods.",
    },
    "Remembered Master": {
        "name": "Remembered Master",
        "summary": "Your renown does not decay after 50.",
    },
    "The Student Surpasses You": {
        "name": "The Student Surpasses You",
        "summary": "Pupils cap at 6, and each gives +3% comprehension. Closes: Seclusion progress is -20%.",
    },
    "Founder of a School": {
        "name": "Founder of a School",
        "summary": "Lineage of Arts gives +15% per taught technique and you may found a minor sect. Closes: You cannot belong to another sect.",
    },

    # === thau (18) ===
    "Pick the Treasure": {
        "name": "Pick the Treasure",
        "summary": "Fights won against cultivators give one extra item roll from their carried equipment.",
    },
    "Pickpocket": {
        "name": "Pickpocket",
        "summary": "Once a season, steal spirit stones in a town (risk of a grudge).",
    },
    "Appraise the Mark": {
        "name": "Appraise the Mark",
        "summary": "You see a foe's carried items before the fight.",
    },
    "Steal Qi": {
        "name": "Steal Qi",
        "summary": "Once per pulse, your hit steals 2 enemy buff stacks (or applies 1 Qi Disruption if none).",
    },
    "Quick Siphon": {
        "name": "Quick Siphon",
        "summary": "Your first steal each fight takes 5 buff stacks instead of 2.",
    },
    "Waterlogged Mark": {
        "name": "Waterlogged Mark",
        "summary": "Deal L5 +15 against a foe at 0 linh lực.",
    },
    "Steal the Art": {
        "name": "Steal the Art",
        "summary": "Your empty art slots hold copies of the foe's last fired non-ward arts at 70% damage.",
    },
    "Quick Study": {
        "name": "Quick Study",
        "summary": "A stolen art's first firing comes at half its cooldown.",
    },
    "Keep the Best": {
        "name": "Keep the Best",
        "summary": "Once per fight, lock a stolen art so it is not replaced.",
    },
    "Faster than the Eye": {
        "name": "Faster than the Eye",
        "summary": "Evade the foe's first hit each fight for certain, and your first steal grants +10% art speed for 5 s.",
    },
    "Snatch": {
        "name": "Snatch",
        "summary": "Your quick arts cost 15% less.",
    },
    "Quick Exit": {
        "name": "Quick Exit",
        "summary": "After stealing 20 buff stacks in a fight, gain +25% escape chance.",
    },
    "Vanish": {
        "name": "Vanish",
        "summary": "Your escape art succeeds for certain if you stole 30+ buff stacks or fired a stolen art this fight.",
    },
    "No Trace": {
        "name": "No Trace",
        "summary": "Fights you flee leave no World Database grudge.",
    },
    "Cover Story": {
        "name": "Cover Story",
        "summary": "Town guards suspect you 50% less.",
    },
    "Whatever They Have Is Yours": {
        "name": "Whatever They Have Is Yours",
        "summary": "Steal Qi steals 5 buff stacks per hit. Closes: You cannot gain buff stacks except by stealing.",
    },
    "The Thousand-Art Thief": {
        "name": "The Thousand-Art Thief",
        "summary": "Stolen arts deal 100% damage and waive cost up to 20% max linh lực per copy. Closes: You may slot at most 1 art of your own.",
    },
    "Wondrous Hand": {
        "name": "Wondrous Hand",
        "summary": "Pick the Treasure grants 2 extra item rolls. Closes: Every world theft has a counted chance to be discovered.",
    },

    # === thien (18) ===
    "Sit Still": {
        "name": "Sit Still",
        "summary": "Each full season of seclusion grants a Stillness charge (cap 3); spend before a fight for +15% linh lực regen.",
    },
    "Calm Breath": {
        "name": "Calm Breath",
        "summary": "Seclusion interrupted by events loses no progress.",
    },
    "Sitting Fight": {
        "name": "Sitting Fight",
        "summary": "In fights, while not hit for 3 s, your regen is +30%.",
    },
    "Form Is Emptiness": {
        "name": "Form Is Emptiness",
        "summary": "The first curse each foe art would place on you fails, and debuff stacks placed on you are 20% fewer.",
    },
    "Let It Pass": {
        "name": "Let It Pass",
        "summary": "Debuff batches on you are 1 pulse shorter.",
    },
    "Empty Hand Calm": {
        "name": "Empty Hand Calm",
        "summary": "With no damaging art slotted, +20% resist all.",
    },
    "Vows": {
        "name": "Vows",
        "summary": "Take up to 3 pre-fight Vows forbidding parts of your loadout; each kept Vow grants L5 +10 and +4% resist all.",
    },
    "Easy Vow": {
        "name": "Easy Vow",
        "summary": "Your first Vow gives +50% of its bonus.",
    },
    "Vow of Silence": {
        "name": "Vow of Silence",
        "summary": "Extra Vow (No Curses): while kept, Silence on you lasts 1 pulse less.",
    },
    "Diamond Body": {
        "name": "Diamond Body",
        "summary": "Your body shield is not worn down by Burn and stops Chaos damage at 30%.",
    },
    "Immovable Seat": {
        "name": "Immovable Seat",
        "summary": "Timer pushback on you does nothing.",
    },
    "Diamond Mind": {
        "name": "Diamond Mind",
        "summary": "While your body shield is up, curses on you last 1 pulse less.",
    },
    "Sudden Insight": {
        "name": "Sudden Insight",
        "summary": "Every 8th season of seclusion brings an Insight: a free technique layer.",
    },
    "Ready Mind": {
        "name": "Ready Mind",
        "summary": "Your Sudden Insight counter starts at 4.",
    },
    "Insight in Battle": {
        "name": "Insight in Battle",
        "summary": "Winning a fight while holding 3 Vows adds 1 to your Insight counter.",
    },
    "The Mind Does Not Move": {
        "name": "The Mind Does Not Move",
        "summary": "Vows grant L5 +14 each and you may take up to 4. Closes: Each fight you break a Vow costs 20 heart demon.",
    },
    "Diamond Never Breaks": {
        "name": "Diamond Never Breaks",
        "summary": "Diamond Body stops Chaos at 50% (the cap). Closes: Your art speed is -25%.",
    },
    "Bright Heart": {
        "name": "Bright Heart",
        "summary": "While above 80% health, each curse placed on you has its duration halved (floor 1 pulse). Closes: Your max health is 15% lower.",
    },

    # === thuong (19) ===
    "Through the Ward": {
        "name": "Through the Ward",
        "summary": "25% of each spear hit skips ward shields (bypass_share 25%).",
    },
    "Find the Seam": {
        "name": "Find the Seam",
        "summary": "Your spear crits apply Sundered.",
    },
    "Bore In": {
        "name": "Bore In",
        "summary": "Consecutive spear hits ignore 3 more resistance points each (cap 15).",
    },
    "First Strike": {
        "name": "First Strike",
        "summary": "Your spear arts' first firing comes after 40% of their cooldown (opening haste +150%).",
    },
    "Keep Them Out": {
        "name": "Keep Them Out",
        "summary": "Until the foe's first art fires, your hits deal L5 +20.",
    },
    "Measured Distance": {
        "name": "Measured Distance",
        "summary": "Your spear arts cannot be evaded in the first 5 s.",
    },
    "Break the Army": {
        "name": "Break the Army",
        "summary": "Your first spear hit deals L5 +1 per 2% of the foe's ward shields as max-health share (cap +50).",
    },
    "Run-Up": {
        "name": "Run-Up",
        "summary": "Each spear hit in the first 10 s gives the next L5 +5 (cap +25).",
    },
    "Trample": {
        "name": "Trample",
        "summary": "Your spear hits in the first 10 s apply 3 Earth debuff stacks for 6 pulses.",
    },
    "Spear Wall": {
        "name": "Spear Wall",
        "summary": "When a quick-tagged hit lands on you, counter-thrust with a spear trigger hit (c_trig 0.45, once per 0.5 s).",
    },
    "Set Against the Charge": {
        "name": "Set Against the Charge",
        "summary": "The foe's first hit each fight meets your block rating +30.",
    },
    "Pin": {
        "name": "Pin",
        "summary": "Your counter-thrusts apply Silence on quick arts for 1 pulse (once per 6 s).",
    },
    "Dragon Combo": {
        "name": "Dragon Combo",
        "summary": "Firing arts within 3 s of your previous art builds Dragon stacks (cap 6); your last-slot art spends them for L5 +8 each.",
    },
    "Dragon Turns": {
        "name": "Dragon Turns",
        "summary": "Dragon stacks decay by 1 per pulse instead of resetting after 3 s.",
    },
    "Dragon Breath": {
        "name": "Dragon Breath",
        "summary": "At 6 Dragon stacks, your next art costs nothing.",
    },
    "The Point Goes Through": {
        "name": "The Point Goes Through",
        "summary": "Through the Ward skips 50% of ward shields. Closes: Your spear hits cannot crit.",
    },
    "Army-Breaker": {
        "name": "Army-Breaker",
        "summary": "Break the Army applies to every spear hit while the foe's ward shields exceed 20% of its max health. Closes: Your spear hits on a foe with no ward shield deal 30% less (L2 -30).",
    },
    "Nine Dragons": {
        "name": "Nine Dragons",
        "summary": "Dragon Combo's cap rises to 12. Closes: You must slot at least 4 arts or Dragon stacks are never gained.",
    },
    "Unbroken Line": {
        "name": "Unbroken Line",
        "summary": "Spear Wall triggers on every hit that lands on you, not only quick ones. Closes: Your arts' cooldowns are 25% longer.",
    },

    # === tinh (19) ===
    "Array in the Sky": {
        "name": "Array in the Sky",
        "summary": "One laid formation follows you as a carried sky ground: 100% foreseen, 70% ambush, 50% blind.",
    },
    "Starlit Ground": {
        "name": "Starlit Ground",
        "summary": "Your formations grant L4 +5 at night.",
    },
    "Shifting Stars": {
        "name": "Shifting Stars",
        "summary": "Your formations cost 20% less upkeep.",
    },
    "Starlight Sees All": {
        "name": "Starlight Sees All",
        "summary": "Each 1 pp of the foe's evade grants you +1 pp accuracy and +0.5 pp crit chance against it.",
    },
    "Star Glint": {
        "name": "Star Glint",
        "summary": "Your Light crits apply Exposed for 1 pulse.",
    },
    "Distant Light": {
        "name": "Distant Light",
        "summary": "Your Light hits ignore 10 resistance points against a foe that evaded you.",
    },
    "A Thousand Li in a Step": {
        "name": "A Thousand Li in a Step",
        "summary": "Travel between known places takes half time; in fights, your first art fires at 50% cooldown.",
    },
    "Night Travel": {
        "name": "Night Travel",
        "summary": "Travel at night is 25% faster.",
    },
    "Star Gate": {
        "name": "Star Gate",
        "summary": "Once a year, travel to any visited place in a single day.",
    },
    "The Dipper Guides": {
        "name": "The Dipper Guides",
        "summary": "Once per season, preview which event choice leads to a fortunate encounter.",
    },
    "Lucky Star": {
        "name": "Lucky Star",
        "summary": "Your fortune shifts crit rolls by 50% more.",
    },
    "Star-Crossed": {
        "name": "Star-Crossed",
        "summary": "A foe with lower fortune has -5 pp crit chance against you.",
    },
    "Falling Stars": {
        "name": "Falling Stars",
        "summary": "Each art hit adds 1 Star (cap 7); at 7, drop a Light/Force meteor trigger hit (c_trig 1.2) and reset.",
    },
    "Wish on a Star": {
        "name": "Wish on a Star",
        "summary": "Each meteor restores 4% of max linh lực.",
    },
    "Starfall Crater": {
        "name": "Starfall Crater",
        "summary": "A meteor applies Sundered.",
    },
    "The Sky Is Your Array": {
        "name": "The Sky Is Your Array",
        "summary": "Array in the Sky carries 2 formations into every fight. Closes: You cannot lay a formation on ground in a foreseen fight.",
    },
    "River of Stars": {
        "name": "River of Stars",
        "summary": "Falling Stars drops a meteor every 5 Stars instead of 7. Closes: Your non-meteor hits deal 25% less (L2 -25).",
    },
    "Seven Stars Aligned": {
        "name": "Seven Stars Aligned",
        "summary": "Gain +1 pp crit chance per Star held (cap +7), and crits add 2 Stars. Closes: Your max health is 20% lower.",
    },
    "Starlit Eye": {
        "name": "Starlit Eye",
        "summary": "Starlight Sees All grants +1 pp crit chance per 1 pp of the foe's evade. Closes: No spare accuracy above foe evade, and your crit damage is -20%.",
    },

    # === tran_seal (19) ===
    "Keep Them Silent": {
        "name": "Keep Them Silent",
        "summary": "Silence you apply has no reapply lockout when a different art reapplies it.",
    },
    "Name the Silence": {
        "name": "Name the Silence",
        "summary": "Silence you apply targets the foe's most-slotted tag.",
    },
    "Muffled": {
        "name": "Muffled",
        "summary": "While the foe is Silenced by you, your hits deal L5 +10.",
    },
    "Sealed Qi": {
        "name": "Sealed Qi",
        "summary": "Your Force hits apply Sealed Qi (3 pulses): costly foe arts above 8% max linh lực fire at half cost and half power.",
    },
    "Close the Points": {
        "name": "Close the Points",
        "summary": "Your Force crits apply 3 Stagnation stacks.",
    },
    "Backed Up": {
        "name": "Backed Up",
        "summary": "While Sealed Qi holds, the foe's linh lực regeneration is dampened by 50.",
    },
    "Bind the Beast": {
        "name": "Bind the Beast",
        "summary": "A creature defeated while bearing your curse can be bound as a companion without a taming roll (once per season).",
    },
    "Beast Fears the Seal": {
        "name": "Beast Fears the Seal",
        "summary": "Creatures deal 10% less damage to you.",
    },
    "Muzzled Companion": {
        "name": "Muzzled Companion",
        "summary": "Take 30% less damage from a foe's companion while its owner bears your curse.",
    },
    "No Escape": {
        "name": "No Escape",
        "summary": "Foes cannot escape from you (their escape roll is skipped).",
    },
    "Walls Close In": {
        "name": "Walls Close In",
        "summary": "Every 10 s apply Cornered (-2 pp evade per stack, cap 5).",
    },
    "Solitary": {
        "name": "Solitary",
        "summary": "A foe with no companion takes L5 +10 from your Force hits.",
    },
    "Break the Seal": {
        "name": "Break the Seal",
        "summary": "At fight start your arts are sealed for 6 s, banking L5 +8 per second (cap +48) shared across your first 3 art hits.",
    },
    "Sealed Defence": {
        "name": "Sealed Defence",
        "summary": "While your arts are sealed, damage you take is dampened by 33.",
    },
    "Controlled Release": {
        "name": "Controlled Release",
        "summary": "Break the Seal spreads across 5 art hits instead of 3 and stores +20% more.",
    },
    "Nothing Moves without Leave": {
        "name": "Nothing Moves without Leave",
        "summary": "Your curses' reapply lockouts are 0. Closes: You can hold at most 2 curses on a target.",
    },
    "Suppressing Heaven": {
        "name": "Suppressing Heaven",
        "summary": "Sealed Qi's threshold tightens to 5% and also caps enemy ward payments. Closes: Your own arts cost 25% more linh lực.",
    },
    "Heaven Prison": {
        "name": "Heaven Prison",
        "summary": "Foes cannot escape, use talismans, or take pills in fights against you. Closes: You cannot escape, use talismans, or take pills either.",
    },
    "Thousand-Year Seal": {
        "name": "Thousand-Year Seal",
        "summary": "Break the Seal may be held up to 15 s (cap +100). Closes: You take 25% more damage while sealed.",
    },

    # === tu_thoi (19) ===
    "Spring Awakening": {
        "name": "Spring Awakening",
        "summary": "In Spring, double fight health regen and +25% herb growth; out of Spring, +10% healing.",
    },
    "First Green": {
        "name": "First Green",
        "summary": "In Spring, start each fight with 10 Wood buff stacks for 10 pulses.",
    },
    "Spring Thaw": {
        "name": "Spring Thaw",
        "summary": "In Spring, Ice stacks on you expire twice as fast.",
    },
    "Summer Fury": {
        "name": "Summer Fury",
        "summary": "In Summer, your hits deal L5 +30; out of Summer, your first art each fight deals L5 +20.",
    },
    "Heat Wave": {
        "name": "Heat Wave",
        "summary": "In Summer, your Burn batches last 1 pulse longer.",
    },
    "Short Nights": {
        "name": "Short Nights",
        "summary": "In Summer, your art speed is +10%.",
    },
    "Autumn's Killing Qi": {
        "name": "Autumn's Killing Qi",
        "summary": "In Autumn, hits below 35% target health deal L5 +40 and grant +1 material roll; out of Autumn, L5 +15.",
    },
    "Reaping": {
        "name": "Reaping",
        "summary": "Herbs harvested in Autumn gain +1 quality step chance.",
    },
    "Bare Branches": {
        "name": "Bare Branches",
        "summary": "In Autumn, your hits strip 1 enemy buff stack (once per pulse).",
    },
    "Winter Stillness": {
        "name": "Winter Stillness",
        "summary": "In Winter, seclusion progress +10% and fight damage taken dampened 15%; out of Winter, dampened 5%.",
    },
    "Frozen Ground": {
        "name": "Frozen Ground",
        "summary": "In Winter, your Cold hits apply 1 extra Ice stack for 6 pulses.",
    },
    "Store for Winter": {
        "name": "Store for Winter",
        "summary": "Pills brewed in Autumn are 10% stronger in Winter.",
    },
    "Every Season Counts": {
        "name": "Every Season Counts",
        "summary": "For each season lived holding this Way, gain +0.1% attack and max health (cap +8%).",
    },
    "Season's Turn": {
        "name": "Season's Turn",
        "summary": "In the first month of each season, start fights with 10 buff stacks of that season's element.",
    },
    "Weather-Wise": {
        "name": "Weather-Wise",
        "summary": "Weather events grant you an extra choice.",
    },
    "Always the Right Season": {
        "name": "Always the Right Season",
        "summary": "Choose one season: its facet's in-season Effects apply all year (half strength out of season). Closes: The other three seasonal facets' Effects never apply.",
    },
    "Endless Summer": {
        "name": "Endless Summer",
        "summary": "Summer Fury's in-season bonus applies in Spring and Autumn too. Closes: Out of those seasons Summer Fury gives nothing, and your regeneration is -25% all year.",
    },
    "The Long Winter": {
        "name": "The Long Winter",
        "summary": "Winter Stillness applies in Autumn and Winter with 25% dampening. Closes: Your regeneration is -25% in every season.",
    },
    "Wheel of the Year": {
        "name": "Wheel of the Year",
        "summary": "Every Season Counts has no cap and counts double in seclusion. Closes: Each failed breakthrough loses 4 seasons of its count.",
    },
}
