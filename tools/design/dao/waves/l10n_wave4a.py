#!/usr/bin/env python3
"""Vietnamese and English localization overlays for Wave 4A combat effects."""
from __future__ import annotations

import unicodedata

L10N_VI_EFFECTS: dict[str, dict[str, str]] = {
    # 1. dao_arm (Đao Đạo)
    "One Cut Splits the Sky": {
        "name": "Nhất Đao Khai Thiên",
        "summary": "Đao pháp có hồi chiêu từ 6 giây trở lên gây L5 +4 mỗi giây vượt quá 5 giây (tối đa +40).",
    },
    "Heft": {
        "name": "Nặng Tay",
        "summary": "Đao pháp mang nhãn chậm bỏ qua 15 điểm kháng Vật Lý trước mục tiêu trên 50% khí huyết.",
    },
    "Cleave Through": {
        "name": "Chém Xuyên",
        "summary": "Hộ thuẫn bị đòn đao của ngươi phá vỡ không thể hồi lại trong 5 giây.",
    },
    "Sweep": {
        "name": "Hoành Tảo",
        "summary": "Đòn đao của ngươi gây 30% sát thương lên toàn bộ hộ thuẫn đang kích hoạt trên mục tiêu.",
    },
    "Clear the Field": {
        "name": "Dọn Trận",
        "summary": "Đòn đao của ngươi tước 1 tầng tăng ích từ chồng tầng lớn nhất của mục tiêu (mỗi nhịp tối đa 1 lần).",
    },
    "Wide Stance": {
        "name": "Thế Rộng",
        "summary": "Nhận +5 chỉ số đỡ đòn cho mỗi đao pháp đã gắn.",
    },
    "Fury": {
        "name": "Cuồng Ý",
        "summary": "Mỗi đòn đao ban 1 tầng Cuồng Nộ (tối đa 20): đòn đao nhận L5 +2 mỗi tầng Cuồng Nộ; suy giảm sau 3 giây không trúng đao.",
    },
    "Roar": {
        "name": "Hống",
        "summary": "Khi đạt 20 tầng Cuồng Nộ, đòn đao kế tiếp chắc chắn chí mạng và đặt lại Cuồng Nộ về 10.",
    },
    "Hot Start": {
        "name": "Khởi Nóng",
        "summary": "Mở đầu mỗi trận với 5 tầng Cuồng Nộ, và Cuồng Nộ không bao giờ giảm xuống dưới 5.",
    },
    "Blood Saber": {
        "name": "Huyết Đao",
        "summary": "Đao pháp có thể trả bằng khí huyết (tỉ lệ 1:1), và mỗi nhịp Chảy Máu ngươi gây ra hồi lại 30% sát thương đó thành khí huyết.",
    },
    "Opened Vein": {
        "name": "Mở Mạch",
        "summary": "Đòn đao chí mạng gây 2 tầng Chảy Máu.",
    },
    "Smell of Blood": {
        "name": "Mùi Máu",
        "summary": "Đòn đao của ngươi gây L5 +10 lên mục tiêu đang Chảy Máu.",
    },
    "Return Stroke": {
        "name": "Hồi Đao",
        "summary": "Khi đỡ đòn giảm sát thương nhận vào, phản công bằng một đòn kích hoạt đao pháp (hệ số kích hoạt 0.5, mỗi 0.75 giây tối đa 1 lần).",
    },
    "Read the Blow": {
        "name": "Đọc Chiêu",
        "summary": "Sau khi đỡ một đòn, đao pháp kế tiếp của ngươi xuất chiêu sớm hơn 0.3 giây.",
    },
    "Stand Your Ground": {
        "name": "Giữ Thế",
        "summary": "Nhận +10% chỉ số đỡ đòn khi đang giữ tầng Cuồng Nộ.",
    },
    "Heaven-Splitting Edge": {
        "name": "Khai Thiên Nhất Đao",
        "summary": "Đao pháp chậm duy nhất đã gắn nhận L5 +60, không thể bị né tránh và luôn chí mạng. Đánh đổi: Chỉ được gắn một chiêu thức gây sát thương.",
    },
    "Mad Saber": {
        "name": "Cuồng Đao",
        "summary": "Cuồng Nộ không có giới hạn và không suy giảm. Đánh đổi: Độ bền hộ thuẫn giảm một nửa và né tránh bằng 0.",
    },
    "Sea of Blood Saber": {
        "name": "Huyết Hải Đao",
        "summary": "Mỗi tầng Chảy Máu trên mục tiêu cộng thêm L5 +3 cho đòn đao của ngươi. Đánh đổi: Không thể hồi khí huyết từ nguồn nào ngoài Chảy Máu và hút huyết.",
    },
    "Answer Every Blow": {
        "name": "Hữu Kích Tất Ứng",
        "summary": "Hồi Đao không còn giới hạn hồi chiêu (chỉ bị giới hạn bởi trần kích hoạt) và đánh ở hệ số kích hoạt 0.7. Đánh đổi: Không thể gắn quá 2 chiêu thức.",
    },
    # 2. dieu (Điếu Đạo)
    "Cast the Line": {
        "name": "Thả Câu",
        "summary": "Mở trận thả dây câu tích 1 Trọng Lượng mỗi giây (tối đa 40); thu dây khi xuất chiêu tiêu hao toàn bộ Trọng Lượng để nhận L5 +2 mỗi điểm.",
    },
    "Early Bite": {
        "name": "Cắn Sớm",
        "summary": "Dây câu khởi đầu mỗi trận với 5 Trọng Lượng.",
    },
    "Recast": {
        "name": "Thả Lại",
        "summary": "Sau khi thu dây, dây câu lập tức được thả lại.",
    },
    "Take the Bait": {
        "name": "Cắn Câu",
        "summary": "Trì hoãn chiêu thức đầu tiên của địch thêm 1.5 giây; lần xuất chiêu đầu đó tốn thêm 25% linh lực và giảm 20% sát thương.",
    },
    "Chum": {
        "name": "Mồi Thả",
        "summary": "Chiêu thức đầu tiên của địch mỗi trận tốn thêm 50% linh lực.",
    },
    "Events Come to You": {
        "name": "Sự Đến Tìm",
        "summary": "Mỗi quý một lần, một sự kiện thuộc loại ngươi chọn tự tìm đến mà không cần đi lại.",
    },
    "The River Gives": {
        "name": "Sông Cho",
        "summary": "Câu cá ở sông hồ thu được linh tài và chắc chắn nhận một bảo vật sau mỗi 10 lần câu trúng.",
    },
    "Lucky Cast": {
        "name": "Lần Thả May",
        "summary": "Nhận +5% cơ duyên khi ở gần vùng nước.",
    },
    "Carp Leaps the Gate": {
        "name": "Cá Chép Vượt Vũ Môn",
        "summary": "Mỗi cảnh giới một lần, câu được linh ngư hiếm ban +2 điểm % tỉ lệ đột phá.",
    },
    "Hooked": {
        "name": "Mắc Câu",
        "summary": "Đòn thu dây gây trạng thái Mắc Câu trong 3 nhịp: tỉ lệ đào thoát của địch giảm 40 điểm % và né tránh bằng 0.",
    },
    "Firm Grip": {
        "name": "Cầm Chắc",
        "summary": "Khi dây câu giữ từ 20 Trọng Lượng trở lên, tỉ lệ đào thoát của địch giảm 20 điểm %.",
    },
    "Line Snaps Back": {
        "name": "Dây Bật",
        "summary": "Nếu địch giải trừ Mắc Câu, phản công bằng một đòn kích hoạt (hệ số kích hoạt 0.5).",
    },
    "Lone Angler": {
        "name": "Độc Điếu",
        "summary": "Khi dây câu giữ từ 10 Trọng Lượng trở lên, nhân đôi tốc độ hồi cả hai bể khí huyết/linh lực và nhận +10 toàn kháng (suy giảm sau 40 giây).",
    },
    "Quiet Days": {
        "name": "Ngày Lặng",
        "summary": "Một quý dành thời gian câu cá giúp tiêu trừ 15 tâm ma.",
    },
    "Snow Hat": {
        "name": "Nón Tuyết",
        "summary": "Các tầng bất lợi Băng trên ngươi yếu đi 25%.",
    },
    "The Fish Comes to the Hook": {
        "name": "Nguyện Giả Thượng Câu",
        "summary": "Thả Câu tích tối đa 75 Trọng Lượng và đòn thu dây có thể đạt L5 +150. Đánh đổi: Các đòn đánh khác của ngươi giảm 30% sát thương (L2 -30).",
    },
    "Cold River": {
        "name": "Hàn Giang",
        "summary": "Độc Điếu kích hoạt ngay từ 5 Trọng Lượng và rút ngắn chú thuật trên ngươi đi 1 nhịp. Đánh đổi: Tốc độ xuất chiêu giảm 30%.",
    },
    "The Straight Hook": {
        "name": "Trực Câu",
        "summary": "Cắn Câu trì hoãn thêm 3 giây, và trước khi địch xuất chiêu đầu tiên, đòn đánh của ngươi xuyên qua 15% hộ thuẫn. Đánh đổi: Không thể thu dây trước 15 giây.",
    },
    # 3. dong_tinh (Động Tĩnh Đạo)
    "Motion": {
        "name": "Động Thế",
        "summary": "Trong Động Thế: +25% tốc độ xuất chiêu và L5 +15 khi đánh trúng, nhưng tốc độ hồi cả hai bể giảm một nửa.",
    },
    "Quick Turn": {
        "name": "Xoay Nhanh",
        "summary": "Chuyển sang Động Thế lập tức xuất chiêu thức sẵn sàng kế tiếp.",
    },
    "Momentum": {
        "name": "Đà Động",
        "summary": "Mỗi chiêu thức xuất ra trong Động Thế ban +2% tốc độ xuất chiêu cho đến khi đổi thế (tối đa +20%).",
    },
    "Stillness": {
        "name": "Tĩnh Thế",
        "summary": "Trong Tĩnh Thế: chiêu thức tạm dừng trong khi đòn đánh thường vẫn hoạt động, hồi cả hai bể tăng gấp ba và sát thương nhận vào giảm 25%.",
    },
    "Settle": {
        "name": "Lắng Xuống",
        "summary": "Chuyển sang Tĩnh Thế thanh tẩy 3 tầng bất lợi.",
    },
    "Calm Eye": {
        "name": "Mắt Tĩnh",
        "summary": "Khi đang ở Tĩnh Thế, nhận +10 điểm % né tránh.",
    },
    "Change of Stance": {
        "name": "Chuyển Thế",
        "summary": "Khởi đầu ở thế đã chọn và chuyển thế theo điều kiện gác (tối thiểu 4 giây mỗi thế; mặc định mỗi 8 giây).",
    },
    "Clean Switch": {
        "name": "Chuyển Gọn",
        "summary": "Chuyển thế ban +20 điểm % né tránh trong 1 giây.",
    },
    "Stance Memory": {
        "name": "Nhớ Thế",
        "summary": "Mỗi lần chuyển thế ban L5 +5 trong 4 giây (tối đa +15).",
    },
    "The Hare Bolts": {
        "name": "Thỏ Thoát",
        "summary": "Mỗi giây ở Tĩnh Thế tích trữ L5 +6 (tối đa +60), chia đều cho 3 đòn chiêu thức đầu tiên khi sang Động Thế.",
    },
    "Ambush Stance": {
        "name": "Thế Phục",
        "summary": "Đòn đánh đầu tiên sau khi vào Động Thế chắc chắn chí mạng.",
    },
    "Long Wait": {
        "name": "Chờ Lâu",
        "summary": "Sau 10 giây liên tục ở Tĩnh Thế, giới hạn tích trữ của Thỏ Thoát tăng lên +80.",
    },
    "Unmoving": {
        "name": "Bất Động Như Sơn",
        "summary": "Trong Tĩnh Thế, đòn đánh thường nhận L5 +3 mỗi giây đứng tại thế (tối đa +45) và chỉ số đỡ đòn tính gấp đôi.",
    },
    "Heavy Seat": {
        "name": "Ngồi Nặng",
        "summary": "Hiệu ứng trì hoãn thời gian lên ngươi vô hiệu khi đang ở Tĩnh Thế.",
    },
    "Patience Repaid": {
        "name": "Nhẫn Được Đền",
        "summary": "Sau 20 giây ở Tĩnh Thế, chuyển sang Động Thế hồi phục 30% linh lực tối đa.",
    },
    "Two Stances, One Master": {
        "name": "Lưỡng Thế Nhất Chủ",
        "summary": "Mỗi thế giữ lại 40% phần thưởng của thế kia. Đánh đổi: Thời gian tối thiểu ở mỗi thế là 8 giây.",
    },
    "Swift as a Fleeing Hare": {
        "name": "Động Như Thoát Thố",
        "summary": "Luôn duy trì Động Thế vĩnh viễn và Động Thế ban +40% tốc độ xuất chiêu. Đánh đổi: Hình phạt hồi phục của Động Thế giữ nguyên và mọi lượng hồi máu nhận vào giảm một nửa.",
    },
    "Still as a Maiden": {
        "name": "Tĩnh Như Xử Nữ",
        "summary": "Luôn duy trì Tĩnh Thế vĩnh viễn, và chiêu thức có thể xuất ra trong Tĩnh Thế với một nửa sát thương. Đánh đổi: Không bao giờ có thể vào Động Thế.",
    },
    "Stillness Gives Birth to Motion": {
        "name": "Tĩnh Cực Sinh Động Đại",
        "summary": "Thỏ Thoát tích trữ L5 +10 mỗi giây (tối đa +100). Đánh đổi: Mỗi lần ở Động Thế kéo dài tối đa 4 giây.",
    },
    # 4. hieu (Hiếu Đạo)
    "Ancestors' Blessing": {
        "name": "Tổ Ấm",
        "summary": "Mỗi quý một lần, nghi lễ từ đường ban phúc +5% cho một dòng chỉ số tự chọn trong suốt quý đó.",
    },
    "Remember the Source": {
        "name": "Nhớ Nguồn",
        "summary": "Tâm ma sinh ra từ các sự kiện gia tộc giảm 30%.",
    },
    "Ancestral Guard": {
        "name": "Tổ Phù Hộ",
        "summary": "Mỗi năm một lần ngoài chiến đấu, sự kiện chí tử giữ ngươi sống sót ở 1 khí huyết.",
    },
    "House Rules": {
        "name": "Gia Phong",
        "summary": "Chọn một gia quy lâu dài khi lĩnh ngộ: cần kiệm, tiết độ, thượng võ (+5% sát thương), hoặc hiếu học.",
    },
    "Family Recipe": {
        "name": "Công Thức Nhà",
        "summary": "Lần chế tác đầu tiên mỗi quý được cộng thêm tỉ lệ tăng bậc phẩm chất.",
    },
    "Honour the Name": {
        "name": "Giữ Tiếng",
        "summary": "Danh vọng tổn thất từ sự kiện và thất bại giảm một nửa.",
    },
    "For the Sect": {
        "name": "Vì Tông Môn",
        "summary": "Nhận +30% cống hiến tông môn và gây +10% sát thương lên kẻ địch của tông môn.",
    },
    "Elder's Favour": {
        "name": "Ơn Trưởng Lão",
        "summary": "Giá cả tại phường thị tông môn giảm 10%.",
    },
    "Sect Shelter": {
        "name": "Môn Che Chở",
        "summary": "NPC thù địch nhận ra tông môn của ngươi giảm 20% tần suất tấn công.",
    },
    "Inherit": {
        "name": "Kế Thừa",
        "summary": "Công pháp học từ sư phụ hoặc truyền thừa khởi đầu ở tầng công pháp 2, và truyền thừa ban thêm một phần thưởng.",
    },
    "Master's Notes": {
        "name": "Ghi Chép Thầy",
        "summary": "Nhận +10% tốc độ tu luyện công pháp.",
    },
    "Successor": {
        "name": "Truyền Nhân",
        "summary": "Khi sư phụ qua đời, người để lại cho ngươi một kỷ vật.",
    },
    "Repay Kindness": {
        "name": "Báo Ân",
        "summary": "Mỗi ân tình đã nhận và báo đáp ban +1% sát thương vĩnh viễn (tối đa +10%).",
    },
    "Thank You": {
        "name": "Cảm Tạ",
        "summary": "Báo đáp một ân tình giúp tiêu trừ 5 tâm ma.",
    },
    "Ungrateful Foe": {
        "name": "Kẻ Vô Ơn",
        "summary": "Đòn đánh lên NPC từng phản bội ân tình gây +20% sát thương.",
    },
    "Lineage Blessing": {
        "name": "Phúc Ấm Tổ Tông",
        "summary": "Tổ Ấm có thể cầu khẩn hàng tháng và ban +8%. Đánh đổi: Không thể đổi tông môn, và rời tông môn sẽ mất phúc vĩnh viễn.",
    },
    "Drink Water, Remember the Source": {
        "name": "Ẩm Thủy Tư Nguyên",
        "summary": "Báo Ân nâng giới hạn sát thương vĩnh viễn lên +20%. Đánh đổi: Ân tình chưa báo quá 10 năm sẽ sinh thêm tâm ma mỗi năm.",
    },
    # 5. hoang_tuyen (Hoàng Tuyền Đạo)
    "Descend": {
        "name": "Hạ Tuyền",
        "summary": "Trước trận chọn độ sâu 0-9: mỗi tầng sâu giảm 5% khí huyết tối đa và ban L5 +6 cho mọi đòn đánh.",
    },
    "Used to the Dark": {
        "name": "Quen Âm",
        "summary": "Mỗi tầng sâu Hạ Tuyền cũng ban +3 kháng Hỗn Độn và kháng Băng.",
    },
    "Spring Water": {
        "name": "Nước Suối",
        "summary": "Mỗi tầng sâu Hạ Tuyền ban +2% hiệu quả hồi phục.",
    },
    "Last Words": {
        "name": "Di Ngôn",
        "summary": "Chiêu thức đã sẵn sàng nhưng thiếu linh lực vẫn xuất chiêu bằng khí huyết (1.5% khí huyết mỗi 1% tiêu hao, mỗi chiêu 6 giây tối đa 1 lần).",
    },
    "Dying Wish": {
        "name": "Nguyện Cuối",
        "summary": "Tại hành động cuối cùng trước khi ngã xuống, mọi chiêu thức đang sẵn sàng đều đồng loạt xuất ra.",
    },
    "Words Remain": {
        "name": "Lời Còn",
        "summary": "Chiêu thức xuất ra qua Di Ngôn gây L5 +15.",
    },
    "Lantern of Souls": {
        "name": "Dẫn Hồn Đăng",
        "summary": "Hạ gục tu sĩ ban Tích Lũy Hồn (tối đa 9); tiêu hao trước trận để nhận +4% sát thương Tâm Thần mỗi tầng.",
    },
    "Lead Gently": {
        "name": "Dẫn Nhẹ",
        "summary": "Khi giữ từ 5 Tích Lũy Hồn trở lên, khóa tâm thần của ngươi ngắn hơn 0.2 giây.",
    },
    "Restless Souls": {
        "name": "Hồn Không Yên",
        "summary": "Hạ gục yêu thú có tỉ lệ 1/4 ban một Tích Lũy Hồn.",
    },
    "Return to the Living": {
        "name": "Hoàn Dương",
        "summary": "Tối đa 2 lần mỗi trận, khi khí huyết vượt lên trên 50% từ mức dưới 25%, nhận L5 +30 trong 6 giây và thanh tẩy 5 tầng bất lợi.",
    },
    "Climb Out": {
        "name": "Leo Lên",
        "summary": "Lượng hồi phục nhận vào khi dưới 25% khí huyết mạnh hơn 40%.",
    },
    "Shed the Grave": {
        "name": "Rũ Đất",
        "summary": "Kích hoạt Hoàn Dương cũng thanh tẩy 1 chú thuật.",
    },
    "Dark Water": {
        "name": "Âm Thủy",
        "summary": "Đòn đánh mang thuộc tính Băng và Hỗn Độn gây 3 tầng Băng và 3 tầng Độc trong 6 nhịp mỗi loại.",
    },
    "Underflow": {
        "name": "Dòng Ngầm",
        "summary": "Đòn đánh Băng của ngươi chuyển hóa 25% sát thương thành Hỗn Độn.",
    },
    "Drink of the Springs": {
        "name": "Uống Suối Vàng",
        "summary": "Kẻ địch mang từ 20 tầng Băng và 20 tầng Độc trở lên bị giảm một nửa tốc độ hồi linh lực.",
    },
    "One Foot Already Below": {
        "name": "Nhất Cước Đạp Âm",
        "summary": "Mỗi tầng sâu Hạ Tuyền ban L5 +8 thay vì +6. Đánh đổi: Lượng hồi phục nhận vào giảm 30%.",
    },
    "The Road to the Springs": {
        "name": "Hoàng Tuyền Lộ",
        "summary": "Di Ngôn không có hồi chiêu riêng và chỉ tốn 1% khí huyết mỗi 1% linh lực. Đánh đổi: Khí huyết tối đa giảm 20%.",
    },
    "Ninefold Lantern": {
        "name": "Cửu Đăng",
        "summary": "Tích Lũy Hồn tối đa tăng lên 18 và mỗi tầng tiêu hao ban +5% sát thương Tâm Thần. Đánh đổi: Đòn đánh không phải Tâm Thần giảm 30% sát thương (L2 -30).",
    },
    "The Springs Run Both Ways": {
        "name": "Lưỡng Tuyền",
        "summary": "Hoàn Dương kích hoạt mỗi khi khí huyết vượt mốc 50% theo chiều tăng mà không cần ngưỡng dưới. Đánh đổi: Khí huyết tối đa giảm 20%.",
    },
    # 6. hong_tran (Hồng Trần Đạo)
    "Coin Is Qi": {
        "name": "Tiền Là Khí",
        "summary": "Trước trận đấu, tiêu linh thạch để nhận L4 +1 mỗi 1% thu nhập tháng đã chi (tối đa +20).",
    },
    "Good Customer": {
        "name": "Khách Quen",
        "summary": "Cửa hàng tại các trấn đã ghé thăm ba lần giảm 5% giá bán.",
    },
    "Guild Friend": {
        "name": "Bạn Phường Hội",
        "summary": "Nhiệm vụ từ phường hội phàm nhân trả thù lao cao hơn 20%.",
    },
    "Bonds of the World": {
        "name": "Duyên Trần",
        "summary": "Mỗi mối duyên với NPC phàm nhân còn giữ ban +1% khí huyết tối đa và -1 tâm ma mỗi sự kiện (tối đa 10).",
    },
    "Letters Home": {
        "name": "Thư Nhà",
        "summary": "Thăm một NPC kết duyên mỗi năm một lần giúp tiêu trừ 10 tâm ma.",
    },
    "Help from Friends": {
        "name": "Bạn Giúp",
        "summary": "Mỗi quý một lần, một NPC kết duyên tặng vật phẩm hoặc tin tức.",
    },
    "Insight from Loss": {
        "name": "Khổ Trung Ngộ Đạo",
        "summary": "Mỗi sự kiện đau buồn (mất duyên, thất bại, đột phá hụt) mang lại tiến độ ngộ đạo song song với tâm ma.",
    },
    "Bear It": {
        "name": "Chịu Đựng",
        "summary": "Tâm ma sinh ra từ các sự kiện đau buồn giảm 25%.",
    },
    "Grief Remembered": {
        "name": "Nhớ Thương",
        "summary": "Mỗi mối duyên đã mất ban +0.5% kháng Tâm Thần vĩnh viễn (tối đa +10%).",
    },
    "Mortal Heart": {
        "name": "Phàm Tâm",
        "summary": "Tâm ma tự tiêu 2 điểm mỗi tháng khi sống ở trấn phàm nhân, và kiểm tra đột phá nhận +1 điểm % khi tâm ma dưới 20.",
    },
    "Home Cooking": {
        "name": "Cơm Nhà",
        "summary": "Dùng bữa tại trấn trước trận đấu ban +5% khí huyết tối đa cho trận đó.",
    },
    "Ordinary Clothes": {
        "name": "Áo Thường Dân",
        "summary": "Tu sĩ thù địch phát hiện ngươi trong trấn ít hơn 20%.",
    },
    "Tempered by Red Dust": {
        "name": "Hồng Trần Luyện Tâm",
        "summary": "Với mỗi 10 năm sống giữa phàm nhân nơi trấn thị, nhận +1% khí huyết tối đa và +1% ngộ tính (tối đa +8%).",
    },
    "Common Sense": {
        "name": "Lẽ Thường",
        "summary": "Các lựa chọn sự kiện đòi hỏi trí tuệ luôn được mở khóa cho ngươi.",
    },
    "Quiet Streets": {
        "name": "Phố Lặng",
        "summary": "Tâm ma trên 50 tiêu tán nhanh gấp đôi khi ở trong trấn.",
    },
    "Cultivated among Mortals": {
        "name": "Đại Ẩn Ẩn Ư Thị",
        "summary": "Sống tại trấn phàm nhân được tính như bế quan tu luyện ở mức 80% hiệu suất. Đánh đổi: Không thể cư trú tại tông môn hay động phủ.",
    },
    "Ten Thousand Fathoms": {
        "name": "Vạn Trượng",
        "summary": "Giới hạn thưởng chuẩn bị của Tiền Là Khí tăng gấp đôi lên L4 +40. Đánh đổi: Linh thạch tiêu hao 2% mỗi tháng cho chi phí sinh hoạt.",
    },
    "Every Bond a Root": {
        "name": "Mỗi Duyên Một Rễ",
        "summary": "Duyên Trần không còn giới hạn số mối duyên phàm nhân được tính. Đánh đổi: Mất một mối duyên gây gấp đôi tâm ma.",
    },
    # 7. huyet (Huyết Đạo)
    "Blood Price": {
        "name": "Huyết Giá",
        "summary": "Khi linh lực dưới 50%, trả chiêu thức bằng khí huyết (1:1) để nhận L5 +10, làm giảm hồi phục khí huyết 25% trong 5 giây.",
    },
    "Clot": {
        "name": "Đông Máu",
        "summary": "Khí huyết dùng trả chiêu thức được trừ dần trong 1 nhịp thay vì mất tức thì.",
    },
    "Blood for Blood": {
        "name": "Máu Đổi Máu",
        "summary": "Sau khi trả chiêu thức bằng khí huyết, đòn đánh kế tiếp hút thêm +3% khí huyết.",
    },
    "Haemorrhage": {
        "name": "Băng Huyết",
        "summary": "Chảy Máu của ngươi cộng dồn tới 10 tầng (thay vì 5) và mỗi nhịp hồi cho ngươi 20% sát thương Chảy Máu gây ra.",
    },
    "Nick": {
        "name": "Cứa",
        "summary": "Đòn chí mạng Vật Lý của ngươi gây 2 tầng Chảy Máu.",
    },
    "Thin Blood": {
        "name": "Máu Loãng",
        "summary": "Mục tiêu mang từ 5 tầng Chảy Máu trở lên bị giảm 25% hồi phục khí huyết.",
    },
    "Blood Shield": {
        "name": "Huyết Thuẫn",
        "summary": "Khí huyết tiêu hao cho chiêu thức chuyển hóa 30% thành Huyết Thuẫn tồn tại 6 giây (tối đa 15% khí huyết tối đa).",
    },
    "Thick Blood": {
        "name": "Huyết Đặc",
        "summary": "Sát thương theo nhịp từ Chảy Máu trên ngươi yếu đi 40%.",
    },
    "Shield of Life": {
        "name": "Thuẫn Sinh",
        "summary": "Lượng hồi máu vượt quá 5% khí huyết tối đa cộng thêm 25% giá trị đó thành Huyết Thuẫn.",
    },
    "Heart Like a Drum": {
        "name": "Tâm Như Cổ",
        "summary": "Nhận +1% hồi phục khí huyết cho mỗi 1% khí huyết tối đa đã trả cho chiêu thức trong 10 giây qua (tối đa +50%).",
    },
    "Second Heart": {
        "name": "Tim Thứ Hai",
        "summary": "Tỉ lệ sinh lực của ngươi được tính cao hơn 20% cho khí huyết khởi đầu.",
    },
    "Red Breath": {
        "name": "Hơi Đỏ",
        "summary": "Khi trên 90% khí huyết, các đòn đánh của ngươi nhận L5 +10.",
    },
    "Awaken the Bloodline": {
        "name": "Huyết Mạch Thức Tỉnh",
        "summary": "Mỗi trận thắng khi dưới 30% khí huyết cộng 1 Độ Thuần Huyết (tối đa 100): +0.3% khí huyết tối đa và +0.2% công kích mỗi điểm.",
    },
    "Blood Remembers": {
        "name": "Máu Nhớ",
        "summary": "Thắng trận khi dưới 30% khí huyết với tâm ma dưới 20 nhận thêm +1 Độ Thuần Huyết.",
    },
    "Dragon Blood Trace": {
        "name": "Vết Long Huyết",
        "summary": "Khi mang Long Đạo, Độ Thuần Huyết tăng nhanh gấp đôi.",
    },
    "Life Is the Only Currency": {
        "name": "Huyết Tức Tiền",
        "summary": "Mọi chiêu thức đều trả bằng khí huyết và hộ thuẫn giữ chỗ tự nạp đầy mà không tốn lượt xuất chiêu. Đánh đổi: Khí huyết tối đa giảm 20% và L5 của Huyết Giá không còn hiệu lực.",
    },
    "Sea of Blood": {
        "name": "Huyết Hải",
        "summary": "Băng Huyết gỡ bỏ hoàn toàn giới hạn tầng Chảy Máu. Đánh đổi: Sát thương ngoài Chảy Máu giảm 30% (L2 -30).",
    },
    "Crimson Aegis": {
        "name": "Huyết Khải",
        "summary": "Huyết Thuẫn chuyển hóa 50% khí huyết đã tiêu tối đa tới 25% khí huyết tối đa. Đánh đổi: Không thể gắn hộ thuẫn vào ô hộ thuẫn.",
    },
    "Bloodline Sovereign": {
        "name": "Huyết Mạch Chí Tôn",
        "summary": "Độ Thuần Huyết cũng cộng tỉ lệ 1:1 vào độ thuần tầng của nguyên tố cao nhất (tối đa +60). Đánh đổi: Tâm ma nhận vào tăng +25%.",
    },
    # 8. ky_go (Kỳ Đạo)
    "Answer Move": {
        "name": "Ứng Thủ",
        "summary": "Chỉ định một chiêu thức của địch trước trận; chiêu thức ghép đôi của ngươi lập tức xuất ra khi chiêu đó kích hoạt với 70% sát thương.",
    },
    "See the Board": {
        "name": "Nhìn Cờ",
        "summary": "Hé lộ thứ tự ô chiêu thức và điều kiện gác của địch trước khi vào trận.",
    },
    "Forced Move": {
        "name": "Nước Ép",
        "summary": "Trì hoãn chiêu thức đầu tiên của địch mỗi trận thêm 0.5 giây.",
    },
    "The Opening": {
        "name": "Bố Cục",
        "summary": "3 chiêu thức gây sát thương không phải phù lục đầu tiên xuất ra tuần tự từ giây thứ 1, cách nhau 0.4 giây, mỗi trận một lần.",
    },
    "First Stone": {
        "name": "Quân Đầu",
        "summary": "Chiêu thức ở ô đầu tiên không tốn linh lực ở lần xuất chiêu đầu tiên.",
    },
    "Shape": {
        "name": "Thế Cờ",
        "summary": "Chiêu thức ở các ô từ 1 đến 3 gây L2 +8.",
    },
    "Probe and Punish": {
        "name": "Thăm Rồi Phạt",
        "summary": "Khi đòn đánh kích hoạt phản đòn, phản sát thương hoặc gai của địch, chiêu thức kế tiếp trong 2 giây nhận L5 +30.",
    },
    "Test Move": {
        "name": "Nước Thử",
        "summary": "Chiêu thức tốn ít linh lực nhất đã gắn giảm 50% tiêu hao linh lực.",
    },
    "Ko Fight": {
        "name": "Tranh Cướp",
        "summary": "Khi địch tái áp dụng một chú thuật ngươi vừa thanh tẩy, miễn nhiễm với nó trong 2 giây.",
    },
    "Sacrifice": {
        "name": "Khí Tử Tranh Tiên",
        "summary": "Tháo một chiêu thức từ 6 giây trở lên tại ô gác để hoàn lại 30% linh lực tối đa và ban cho các chiêu khác +12% sát thương và -10% tiêu hao.",
    },
    "Small Loss": {
        "name": "Mất Ít",
        "summary": "Ô của chiêu thức đã hy sinh xuất thêm một đòn đánh thường.",
    },
    "Living Group": {
        "name": "Nhóm Sống",
        "summary": "Sau khi thí quân, chú thuật trên ngươi giảm 1 nhịp hiệu lực.",
    },
    "Counting": {
        "name": "Đếm Mục",
        "summary": "Sau 20 giây, nhận L5 +10 cho mỗi chiêu thức đủ linh lực vượt trội hơn địch (tối đa +40).",
    },
    "Patient Endgame": {
        "name": "Tàn Cục Kiên Nhẫn",
        "summary": "Sau 20 giây giao chiến, chi phí linh lực chiêu thức của ngươi giảm 10%.",
    },
    "Resign": {
        "name": "Đầu Hàng",
        "summary": "Mỗi trận một lần sau 20 giây, nếu tỉ lệ khí huyết của địch gấp 3 lần ngươi, chiêu thức đào thoát đã gắn chắc chắn thành công.",
    },
    "Every Move Was Planned": {
        "name": "Mỗi Nước Đều Tính",
        "summary": "Đặt hai điều kiện gác cho mỗi chiêu thức và chỉ định 2 chiêu địch với Ứng Thủ. Đánh đổi: Thưởng tốc độ xuất chiêu chỉ tính một nửa.",
    },
    "The World in One Game": {
        "name": "Nhất Cục Thiên Hạ",
        "summary": "Bố Cục xuất 5 chiêu thức tuần tự thay vì 3. Đánh đổi: Sau giai đoạn khai cuộc, chiêu thức tốn thêm 20% linh lực.",
    },
    "Sacrifice the Dragon": {
        "name": "Thí Long",
        "summary": "Khí Tử Tranh Tiên có thể kích hoạt hai lần trong một trận. Đánh đổi: Linh lực tối đa giảm 10%.",
    },
    # 9. menh (Mệnh Đạo)
    "Your Star": {
        "name": "Bản Mệnh Tinh",
        "summary": "Nhận một trong 12 Tinh Tú ban phúc cố định +8% chỉ số gắn liền với mệnh bàn.",
    },
    "Lucky Hour": {
        "name": "Giờ Hoàng Đạo",
        "summary": "Đột phá thực hiện trong tháng của Bản Mệnh Tinh nhận +1 điểm %.",
    },
    "Star's Shelter": {
        "name": "Sao Che",
        "summary": "Đòn chí mạng đầu tiên nhắm vào ngươi mỗi trận bị hóa giải thành đòn đánh thường.",
    },
    "Favoured by Heaven": {
        "name": "Thiên Mệnh Sở Quy",
        "summary": "Độ lệch có lợi từ khí vận lên các lượt tung xác suất chiến đấu được nhân đôi.",
    },
    "Lucky Escape": {
        "name": "Thoát Hiểm May",
        "summary": "Khí vận của ngươi cũng đẩy cao tỉ lệ đào thoát thành công.",
    },
    "Windfall": {
        "name": "Lộc Trời",
        "summary": "Trận thắng mang lại thêm 10% linh thạch và nguyên liệu.",
    },
    "Read the Omens": {
        "name": "Xem Quẻ",
        "summary": "Mỗi quý một lần, tiên tri sự kiện thế giới kế tiếp và chọn đón nhận hoặc né tránh.",
    },
    "Foreknowledge": {
        "name": "Biết Trước",
        "summary": "Khi mở trận, hé lộ điều kiện gác và thứ tự ô chiêu thức của địch.",
    },
    "Ill Omen Avoided": {
        "name": "Tránh Hung",
        "summary": "Sự kiện đầu tiên mỗi năm làm hao tổn thọ nguyên chỉ tốn một nửa.",
    },
    "Fated Blow": {
        "name": "Số Kích",
        "summary": "Mỗi đòn đánh trúng thứ 8 của ngươi chắc chắn chí mạng theo bộ đếm định sẵn.",
    },
    "Fated Dodge": {
        "name": "Số Né",
        "summary": "Mỗi đòn đánh thứ 8 nhắm vào ngươi chắc chắn được né tránh theo bộ đếm định sẵn.",
    },
    "Fate's Margin": {
        "name": "Lề Số Mệnh",
        "summary": "Các bộ đếm Số Mệnh khởi đầu mỗi trận đã nạp sẵn ở mức 4.",
    },
    "Ill Star": {
        "name": "Hung Tinh Chiếu",
        "summary": "Đòn đánh nguyền rủa địch bằng Hung Tinh trong 3 nhịp, kéo giảm xác suất chí mạng, né tránh, trạng thái và đào thoát của địch.",
    },
    "Jinx": {
        "name": "Xui Xẻo",
        "summary": "Lần áp dụng trạng thái đầu tiên của địch lên ngươi mỗi trận tự động thất bại.",
    },
    "Bad Luck Spreads": {
        "name": "Vận Xui Lan",
        "summary": "Chú thuật của ngươi nhận +10 điểm % tỉ lệ hiệu lực trước kẻ địch có khí vận thấp hơn.",
    },
    "The Heavens Bend": {
        "name": "Thiên Tùy Nhân Nguyện",
        "summary": "Chuyển hóa một tỉ lệ tự chọn (chí mạng, né tránh hoặc trạng thái) thành thước đo đếm định sẵn. Đánh đổi: Khí vận không còn tác dụng với ngươi.",
    },
    "Heaven's Secret": {
        "name": "Thiên Cơ",
        "summary": "Xem Quẻ có thể thi triển mỗi tháng một lần thay vì mỗi quý. Đánh đổi: Mỗi lần xem quẻ gây thêm 3 tâm ma.",
    },
    "Child of Fortune": {
        "name": "Thiên Mệnh Chi Tử",
        "summary": "Độ lệch có lợi từ khí vận lên các lượt xác suất tăng gấp ba. Đánh đổi: Không thể dùng xác suất bộ đếm: mọi thứ phụ thuộc hoàn toàn vào lượt tung.",
    },
    "Change Your Star": {
        "name": "Cải Tinh",
        "summary": "Nhận thêm một phúc lành Tinh Tú thứ hai song song với Tinh Tú đầu. Đánh đổi: Khí vận của ngươi giảm một nửa.",
    },
    # 10. mi (Mị Đạo)
    "Allure": {
        "name": "Mị Lực",
        "summary": "Kẻ địch không vượt cảnh giới ngươi gây ít hơn 10% sát thương, và đòn chí mạng của chúng giảm 20% sát thương.",
    },
    "Soft Gaze": {
        "name": "Ánh Mắt Dịu",
        "summary": "Đòn đánh đầu tiên của địch mỗi trận bị giảm 30% sát thương.",
    },
    "Captivating": {
        "name": "Quyến Rũ",
        "summary": "Các sự kiện thế giới có hướng thuyết phục luôn mở khóa lựa chọn cho ngươi.",
    },
    "Turn Enemies": {
        "name": "Hóa Địch Thành Bạn",
        "summary": "Mỗi quý một lần, thuyết phục một cuộc chạm trán NPC thù địch trở về trung lập mà không cần giao chiến.",
    },
    "Discount": {
        "name": "Bớt Giá",
        "summary": "Hưởng ưu đãi giảm 5% giá mua tại mọi cửa hàng.",
    },
    "Favour Owed": {
        "name": "Nợ Ân Tình",
        "summary": "NPC thù địch được ngươi thuyết phục sẽ nợ ngươi một sự kiện báo đáp sau này.",
    },
    "Enthral": {
        "name": "Mê Hoặc",
        "summary": "Đòn Tâm Thần của ngươi đồng thời gây Hô Hấp Nặng và Phong Mạch dưới dạng Mê Hoặc (khóa tái áp dụng 6 giây).",
    },
    "Lingering Charm": {
        "name": "Mê Lâu",
        "summary": "Chú thuật Mê Hoặc kéo dài thêm 1 nhịp (giới hạn 1-5).",
    },
    "Charmed Wound": {
        "name": "Vết Thương Ngọt",
        "summary": "Đòn đánh lên kẻ địch đang bị Mê Hoặc hút 3% khí huyết.",
    },
    "Fox Fire": {
        "name": "Hồ Hỏa",
        "summary": "Hỏa pháp nhận thêm một phần sát thương Tâm Thần bằng 15% sát thương gốc (dùng chung khóa tâm thần).",
    },
    "Fox Light": {
        "name": "Ánh Cáo",
        "summary": "Mỗi đòn Hỏa thứ 4 gây 1 tầng Lơi Hồn.",
    },
    "Nine Lives": {
        "name": "Chín Mạng",
        "summary": "Mỗi trận một lần, từ chối ngã xuống và giữ lại 1 khí huyết.",
    },
    "One Glance Topples a City": {
        "name": "Nhất Cố Khuynh Thành",
        "summary": "Khi mở trận, Mê Hoặc địch trong 3 giây và trì hoãn chiêu đầu tiên của địch thêm 1 giây.",
    },
    "Second Glance": {
        "name": "Tái Cố",
        "summary": "Mê Hoặc lúc mở trận kéo dài thêm 1 giây.",
    },
    "Look Away": {
        "name": "Quay Đi",
        "summary": "Trong thời gian bị Mê Hoặc, địch không thể tung đòn chí mạng.",
    },
    "No One Will Strike You": {
        "name": "Vô Nhân Nhẫn Kích",
        "summary": "Thời gian khóa tái áp dụng của Mê Hoặc giảm một nửa xuống 3 giây. Đánh đổi: Đòn đánh của ngươi giảm 30% sát thương (L2 -30).",
    },
    "Nine-Tailed Fox": {
        "name": "Cửu Vĩ Hồ",
        "summary": "Phần sát thương Tâm Thần cộng thêm của Hồ Hỏa tăng lên 30%. Đánh đổi: Không thể gắn chiêu thức Tâm Thần.",
    },
    "City-Toppling Beauty": {
        "name": "Khuynh Quốc Khuynh Thành",
        "summary": "Mị Lực cũng làm suy giảm kẻ địch cao hơn ngươi một cảnh giới. Đánh đổi: Thù oán từ đối thủ dành cho ngươi tăng gấp đôi.",
    },
    # 11. nhan (Nhẫn Đạo)
    "Patience": {
        "name": "Kiên Nhẫn",
        "summary": "Sau 15 giây, nhận L5 +2 mỗi giây (tối đa +60); trước 15 giây, đòn đánh giảm 15% sát thương.",
    },
    "Patient Start": {
        "name": "Khởi Chậm",
        "summary": "Trong 15 giây đầu tiên, sát thương ngươi nhận vào giảm 15%.",
    },
    "Outlast": {
        "name": "Bền Hơn",
        "summary": "Sau 45 giây giao chiến, nhận +30% hồi phục cho cả hai bể khí huyết và linh lực.",
    },
    "Endured Strength": {
        "name": "Nhẫn Lực",
        "summary": "Tích trữ 20% sát thương khí huyết nhận vào (tối đa 50% khí huyết tối đa); mỗi chiêu thức tiêu tối đa 5% để nhận tới L5 +25.",
    },
    "Bite the Lip": {
        "name": "Cắn Môi",
        "summary": "3 đòn đánh đầu tiên nhắm vào ngươi mỗi trận bị giảm 15% sát thương.",
    },
    "Overflow of Pain": {
        "name": "Tràn Đau",
        "summary": "Khi kho Nhẫn Lực đầy, đòn đánh thường cũng tiêu hao từ kho đó.",
    },
    "Iron Will": {
        "name": "Ý Chí Sắt",
        "summary": "Mỗi chú thuật giáng lên ngươi cộng 3% khí huyết tối đa vào Nhẫn Lực (hoặc hồi 2% nếu không có kho).",
    },
    "Shrug": {
        "name": "Nhún Vai",
        "summary": "Chú thuật trên ngươi giảm 1 nhịp hiệu lực (giới hạn 1-5).",
    },
    "Will Holds": {
        "name": "Ý Vững",
        "summary": "Kháng tuyệt đối các hiệu ứng Khiếp Sợ và Mê Hoặc.",
    },
    "Last Stand": {
        "name": "Tử Thủ",
        "summary": "Mỗi trận một lần khi dưới 20% khí huyết, giải phóng toàn bộ kho thành đòn kích hoạt Cương Lực và nhận một nửa làm hộ thể cương khí.",
    },
    "Dig In": {
        "name": "Bám Trụ",
        "summary": "Khi dưới 30% khí huyết, nhận +20 chỉ số đỡ đòn.",
    },
    "Stand Until Dawn": {
        "name": "Đứng Đến Sáng",
        "summary": "Sau khi Tử Thủ kích hoạt, nhân đôi hồi phục khí huyết trong 6 giây.",
    },
    "Slow Burn": {
        "name": "Âm Ỉ",
        "summary": "Mỗi nhịp cộng thêm +0.01 điểm % hồi phục khí huyết cố định trong suốt trận (tối đa +0.6 điểm %).",
    },
    "Warm Coals": {
        "name": "Than Ấm",
        "summary": "Mở đầu mỗi trận với +20% hồi phục khí huyết từ Âm Ỉ.",
    },
    "Never Out": {
        "name": "Không Tắt",
        "summary": "Trì Trệ không thể làm giảm lượng hồi phục nhận được từ Âm Ỉ.",
    },
    "Whoever Lasts, Wins": {
        "name": "Nhẫn Giả Thắng",
        "summary": "Kiên Nhẫn không có giới hạn và bắt đầu tăng tiến từ giây thứ 10 thay vì 15. Đánh đổi: Trước 10 giây, đòn đánh giảm 40% sát thương.",
    },
    "Endure a Moment": {
        "name": "Nhẫn Nhất Thời",
        "summary": "Nhẫn Lực tích trữ 40% sát thương nhận vào tới tối đa 100% khí huyết tối đa. Đánh đổi: Độ bền hộ thuẫn giảm một nửa.",
    },
    "Wind and Waves Fall Still": {
        "name": "Phong Bình Lãng Tĩnh",
        "summary": "Âm Ỉ cộng thêm +0.02 điểm % hồi phục khí huyết cố định mỗi nhịp (tối đa +1.0 điểm %). Đánh đổi: Đòn đánh giảm 20% sát thương (L2 -20).",
    },
    # 12. phong (Phong Đạo)
    "Over the Limit": {
        "name": "Quá Hạn",
        "summary": "Tốc độ xuất chiêu bị cắt bởi giới hạn hồi chiêu tối thiểu chuyển hóa thành L5 +1 mỗi 10% bị cắt (tối đa +40).",
    },
    "Quickening": {
        "name": "Tăng Tốc",
        "summary": "Mỗi chiêu thức xuất ra ban 1 tầng Phong tăng ích trong 4 nhịp.",
    },
    "Second Wind": {
        "name": "Hồi Phong",
        "summary": "Khi linh lực xuống dưới 25%, tiêu hao một nửa số tầng Phong để hồi phục 0.5% linh lực tối đa mỗi tầng.",
    },
    "Leaf in the Wind": {
        "name": "Diệp Tùy Phong",
        "summary": "Mỗi đòn né tránh thành công ban 2 tầng Phong tăng ích trong 6 nhịp và hồi 0.4% linh lực tối đa.",
    },
    "Slip": {
        "name": "Trượt",
        "summary": "Sau khi né một đòn đánh, đòn đánh kế tiếp của ngươi không thể bị né tránh.",
    },
    "Light Body": {
        "name": "Thân Nhẹ",
        "summary": "Nhận +1 điểm % né tránh cho mỗi 10 tầng Phong tăng ích đang giữ (tối đa +6).",
    },
    "A Thousand Cuts": {
        "name": "Thiên Đao Vạn Quả",
        "summary": "Phong pháp mang nhãn nhanh gây 1 tầng Chảy Máu và 1 tầng Phong bất lợi (4 nhịp); Chảy Máu cộng dồn tới 8 tầng.",
    },
    "Wind Shear": {
        "name": "Phong Tiễn",
        "summary": "Đòn đánh Vật Lý gây L5 +12 lên kẻ địch từng né được đòn của ngươi trong trận.",
    },
    "Cutting Air": {
        "name": "Không Khí Cắt",
        "summary": "Đòn đánh thường của ngươi gây 1 tầng Phong bất lợi trong 4 nhịp.",
    },
    "Speed Is Lightning": {
        "name": "Tốc Tức Lôi",
        "summary": "Mỗi tầng Phong tăng ích đang giữ cũng tính như 0.5 tầng Lôi tăng ích cho tỉ lệ chí mạng và chính xác.",
    },
    "Downburst": {
        "name": "Gió Giật Xuống",
        "summary": "Khi chiêu thức tung đòn chí mạng, nhận 2 tầng Phong tăng ích trong 4 nhịp.",
    },
    "Eye of Calm": {
        "name": "Mắt Lặng",
        "summary": "Khi giữ từ 30 tầng Phong tăng ích trở lên, 15% tỉ lệ né tránh cũng áp dụng cho sát thương theo nhịp.",
    },
    "Never in One Place": {
        "name": "Vô Định Xứ",
        "summary": "Chiêu thức đào thoát không mất thời gian vận khí và kích hoạt tức thì tại điều kiện gác; nếu thất bại, hồi chiêu giảm một nửa.",
    },
    "Wind at the Back": {
        "name": "Gió Sau Lưng",
        "summary": "Trận đấu kết thúc bằng đào thoát không bị tính là thất bại gây tâm ma.",
    },
    "Weather Sense": {
        "name": "Biết Trời",
        "summary": "Các sự kiện di chuyển gặp bão tố mở khóa thêm một lựa chọn cho ngươi.",
    },
    "Flowing Wind": {
        "name": "Lưu Phong",
        "summary": "Mỗi 1 điểm % né tránh vượt quá trần né tránh chuyển hóa thành +2 chỉ số đỡ đòn. Đánh đổi: Khí huyết tối đa giảm 30%.",
    },
    "The Wind Has No Floor": {
        "name": "Phong Vô Để",
        "summary": "Giới hạn hồi chiêu tối thiểu của ngươi giảm 20%. Đánh đổi: Chiêu thức tốn thêm 40% linh lực.",
    },
    "Ten Thousand Blades": {
        "name": "Vạn Nhận",
        "summary": "Chiêu thức nhanh đánh hai lần với 50% sát thương mỗi lần. Đánh đổi: Không thể gắn chiêu thức mang nhãn chậm.",
    },
    "Clear Breeze": {
        "name": "Thanh Phong",
        "summary": "Các tầng Phong tăng ích không bao giờ hết hạn miễn là ngươi đã né tránh trong 4 giây qua. Đánh đổi: Không thể gắn hộ thuẫn có hiệu ứng đỡ đòn.",
    },
}

L10N_EN_EFFECTS: dict[str, dict[str, str]] = {
    # 1. dao_arm
    "One Cut Splits the Sky": {
        "name": "One Cut Splits the Sky",
        "summary": "Your saber arts with a cooldown of 6 s or more deal L5 +4 per second above 5 s (cap +40).",
    },
    "Heft": {
        "name": "Heft",
        "summary": "Your slow-tagged saber arts ignore 15 Physical resistance points against foes above 50% health.",
    },
    "Cleave Through": {
        "name": "Cleave Through",
        "summary": "A ward shield your saber hit breaks cannot recharge for 5 s.",
    },
    "Sweep": {
        "name": "Sweep",
        "summary": "Your saber hits deal 30% of their damage across every active ward shield on the target.",
    },
    "Clear the Field": {
        "name": "Clear the Field",
        "summary": "Your saber hits strip 1 buff stack from the target's largest pile (once per pulse).",
    },
    "Wide Stance": {
        "name": "Wide Stance",
        "summary": "Gain +5 block rating per slotted saber art.",
    },
    "Fury": {
        "name": "Fury",
        "summary": "Each saber hit grants 1 Fury (cap 20): L5 +2 per Fury on saber hits; decays after 3 s without a saber hit.",
    },
    "Roar": {
        "name": "Roar",
        "summary": "At 20 Fury, your next saber hit crits for certain and resets Fury to 10.",
    },
    "Hot Start": {
        "name": "Hot Start",
        "summary": "Begin each fight with 5 Fury, and Fury never falls below 5.",
    },
    "Blood Saber": {
        "name": "Blood Saber",
        "summary": "Your saber arts may be paid in health (1:1), and each Bleed tick you deal heals you for 30% of its damage.",
    },
    "Opened Vein": {
        "name": "Opened Vein",
        "summary": "Your saber crits apply 2 Bleed stacks.",
    },
    "Smell of Blood": {
        "name": "Smell of Blood",
        "summary": "Your saber hits deal L5 +10 to a Bleeding target.",
    },
    "Return Stroke": {
        "name": "Return Stroke",
        "summary": "When your block reduces an incoming hit, counter with a saber trigger hit (c_trig 0.5, once per 0.75 s).",
    },
    "Read the Blow": {
        "name": "Read the Blow",
        "summary": "After you block a hit, your next saber art fires 0.3 s sooner.",
    },
    "Stand Your Ground": {
        "name": "Stand Your Ground",
        "summary": "Gain +10% block rating while you hold Fury.",
    },
    "Heaven-Splitting Edge": {
        "name": "Heaven-Splitting Edge",
        "summary": "Your one slotted slow saber art gains L5 +60, cannot be evaded, and always crits. Closes: You may slot only one damaging art.",
    },
    "Mad Saber": {
        "name": "Mad Saber",
        "summary": "Fury has no cap and does not decay. Closes: Your ward strength is halved and your evade is 0.",
    },
    "Sea of Blood Saber": {
        "name": "Sea of Blood Saber",
        "summary": "Every Bleed stack on the target adds L5 +3 to your saber hits. Closes: You cannot heal from any source except Bleed and leech.",
    },
    "Answer Every Blow": {
        "name": "Answer Every Blow",
        "summary": "Return Stroke has no cooldown limit (bounded by trig_cap) and strikes at c_trig 0.7. Closes: You cannot slot more than 2 arts.",
    },
    # 2. dieu
    "Cast the Line": {
        "name": "Cast the Line",
        "summary": "Cast a Line at fight start gaining 1 Weight/s (cap 40); reeling in on your art consumes Weight for L5 +2 each.",
    },
    "Early Bite": {
        "name": "Early Bite",
        "summary": "Your Line starts each fight with 5 Weight.",
    },
    "Recast": {
        "name": "Recast",
        "summary": "After a reel-in, your Line is immediately recast.",
    },
    "Take the Bait": {
        "name": "Take the Bait",
        "summary": "Delay the foe's first art by 1.5 s; that first firing costs 25% more linh lực and deals 20% less.",
    },
    "Chum": {
        "name": "Chum",
        "summary": "The foe's first art each fight costs 50% more linh lực.",
    },
    "Events Come to You": {
        "name": "Events Come to You",
        "summary": "Once a season, an event of your chosen type comes to you without travel.",
    },
    "The River Gives": {
        "name": "The River Gives",
        "summary": "Fishing at rivers and lakes yields spirit materials and a guaranteed treasure every 10th catch.",
    },
    "Lucky Cast": {
        "name": "Lucky Cast",
        "summary": "Gain +5% cơ duyên fortune near water.",
    },
    "Carp Leaps the Gate": {
        "name": "Carp Leaps the Gate",
        "summary": "Once per realm, a rare catch grants +2 pp breakthrough chance.",
    },
    "Hooked": {
        "name": "Hooked",
        "summary": "Your reel-in hit applies Hooked for 3 pulses: foe escape chance -40 pp and evade set to 0.",
    },
    "Firm Grip": {
        "name": "Firm Grip",
        "summary": "While your Line holds 20+ Weight, the foe's escape chance is -20 pp.",
    },
    "Line Snaps Back": {
        "name": "Line Snaps Back",
        "summary": "If the foe cleanses Hooked, strike back with a trigger hit (c_trig 0.5).",
    },
    "Lone Angler": {
        "name": "Lone Angler",
        "summary": "While your Line holds 10+ Weight, double both pool regenerations and gain +10 all resist (decays past 40 s).",
    },
    "Quiet Days": {
        "name": "Quiet Days",
        "summary": "A season spent fishing removes 15 heart demon.",
    },
    "Snow Hat": {
        "name": "Snow Hat",
        "summary": "Ice debuff stacks on you are 25% weaker.",
    },
    "The Fish Comes to the Hook": {
        "name": "The Fish Comes to the Hook",
        "summary": "Cast the Line caps at 75 Weight and the reel-in hit may reach L5 +150. Closes: Your other hits deal 30% less (L2 -30).",
    },
    "Cold River": {
        "name": "Cold River",
        "summary": "Lone Angler activates at 5 Weight and shortens curses on you by 1 pulse. Closes: Your art speed is -30%.",
    },
    "The Straight Hook": {
        "name": "The Straight Hook",
        "summary": "Take the Bait delays by 3 s, and until the foe's first art fires your hits gain 15% ward bypass. Closes: You cannot reel in before 15 s.",
    },
    # 3. dong_tinh
    "Motion": {
        "name": "Motion",
        "summary": "In Motion stance: +25% art speed and L5 +15 on hits, while pool regeneration is halved.",
    },
    "Quick Turn": {
        "name": "Quick Turn",
        "summary": "Switching into Motion fires your next ready art immediately.",
    },
    "Momentum": {
        "name": "Momentum",
        "summary": "Each art fired in Motion grants +2% art speed until you switch (cap +20%).",
    },
    "Stillness": {
        "name": "Stillness",
        "summary": "In Stillness stance: arts pause while basic attack runs, pool regeneration triples, and damage taken is dampened 25%.",
    },
    "Settle": {
        "name": "Settle",
        "summary": "Switching into Stillness cleanses 3 debuff stacks.",
    },
    "Calm Eye": {
        "name": "Calm Eye",
        "summary": "While in Stillness stance, gain +10 pp evade.",
    },
    "Change of Stance": {
        "name": "Change of Stance",
        "summary": "Start in your chosen stance and switch on your guard (minimum 4 s per stance; default every 8 s).",
    },
    "Clean Switch": {
        "name": "Clean Switch",
        "summary": "Switching stance grants +20 pp evade for 1 s.",
    },
    "Stance Memory": {
        "name": "Stance Memory",
        "summary": "Each stance switch grants L5 +5 for 4 s (cap +15).",
    },
    "The Hare Bolts": {
        "name": "The Hare Bolts",
        "summary": "Each second in Stillness stores L5 +6 (cap +60), split evenly across your first 3 art hits in Motion.",
    },
    "Ambush Stance": {
        "name": "Ambush Stance",
        "summary": "Your first hit after entering Motion crits for certain.",
    },
    "Long Wait": {
        "name": "Long Wait",
        "summary": "After 10 s straight in Stillness, The Hare Bolts cap rises to +80.",
    },
    "Unmoving": {
        "name": "Unmoving",
        "summary": "In Stillness, your basic attack gains L5 +3 per second spent there (cap +45) and block counts double.",
    },
    "Heavy Seat": {
        "name": "Heavy Seat",
        "summary": "Timer delays on you do nothing while in Stillness.",
    },
    "Patience Repaid": {
        "name": "Patience Repaid",
        "summary": "After 20 s in Stillness, switching into Motion restores 30% max linh lực.",
    },
    "Two Stances, One Master": {
        "name": "Two Stances, One Master",
        "summary": "Each stance retains 40% of the other stance's bonuses. Closes: Your minimum time in each stance is 8 s.",
    },
    "Swift as a Fleeing Hare": {
        "name": "Swift as a Fleeing Hare",
        "summary": "You remain permanently in Motion and Motion grants +40% art speed. Closes: Motion's regeneration penalty stays and all healing received is halved.",
    },
    "Still as a Maiden": {
        "name": "Still as a Maiden",
        "summary": "You remain permanently in Stillness, and your arts may fire in Stillness at half damage. Closes: You can never enter Motion.",
    },
    "Stillness Gives Birth to Motion": {
        "name": "Stillness Gives Birth to Motion",
        "summary": "The Hare Bolts stores L5 +10 per second (cap +100). Closes: Each Motion stint lasts at most 4 s.",
    },
    # 4. hieu
    "Ancestors' Blessing": {
        "name": "Ancestors' Blessing",
        "summary": "Once per season, an ancestral shrine rite grants a +5% blessing to one chosen stat line for the season.",
    },
    "Remember the Source": {
        "name": "Remember the Source",
        "summary": "Heart demon gained from family events is reduced by 30%.",
    },
    "Ancestral Guard": {
        "name": "Ancestral Guard",
        "summary": "Once per year outside fights, a fatal event leaves you alive at 1 health.",
    },
    "House Rules": {
        "name": "House Rules",
        "summary": "Choose a lasting family rule at the glimpse: diligence, thrift, martial (+5% damage), or scholarship.",
    },
    "Family Recipe": {
        "name": "Family Recipe",
        "summary": "Your first craft each season gains a bonus quality-step chance.",
    },
    "Honour the Name": {
        "name": "Honour the Name",
        "summary": "Renown losses from events and defeats are halved.",
    },
    "For the Sect": {
        "name": "For the Sect",
        "summary": "Earn +30% sect contribution and deal +10% damage against your sect's enemies.",
    },
    "Elder's Favour": {
        "name": "Elder's Favour",
        "summary": "Sect market prices are 10% lower.",
    },
    "Sect Shelter": {
        "name": "Sect Shelter",
        "summary": "Hostile NPCs who recognize your sect attack you 20% less often.",
    },
    "Inherit": {
        "name": "Inherit",
        "summary": "Techniques learned from masters or inheritances start at technique layer 2, and inheritances yield one extra reward.",
    },
    "Master's Notes": {
        "name": "Master's Notes",
        "summary": "Gain +10% technique mastery speed.",
    },
    "Successor": {
        "name": "Successor",
        "summary": "When a master NPC passes away, they leave you a keepsake item.",
    },
    "Repay Kindness": {
        "name": "Repay Kindness",
        "summary": "Each kindness received and repaid grants +1% permanent damage (cap +10%).",
    },
    "Thank You": {
        "name": "Thank You",
        "summary": "Repaying a kindness removes 5 heart demon.",
    },
    "Ungrateful Foe": {
        "name": "Ungrateful Foe",
        "summary": "Your hits against an NPC who betrayed a kindness deal +20% damage.",
    },
    "Lineage Blessing": {
        "name": "Lineage Blessing",
        "summary": "Ancestors' Blessing may be invoked monthly and grants +8%. Closes: You cannot change your sect, and leaving it forfeits the blessing permanently.",
    },
    "Drink Water, Remember the Source": {
        "name": "Drink Water, Remember the Source",
        "summary": "Repay Kindness raises its permanent damage cap to +20%. Closes: Unrepaid kindnesses older than 10 years add heart demon every year.",
    },
    # 5. hoang_tuyen
    "Descend": {
        "name": "Descend",
        "summary": "Before a fight choose depth 0-9: each depth lowers max health 5% and grants L5 +6 on all hits.",
    },
    "Used to the Dark": {
        "name": "Used to the Dark",
        "summary": "Each Descend depth also grants +3 Chaos and Cold resistance.",
    },
    "Spring Water": {
        "name": "Spring Water",
        "summary": "Each Descend depth grants +2% healing.",
    },
    "Last Words": {
        "name": "Last Words",
        "summary": "Ready arts you cannot pay in linh lực fire anyway in health (1.5% health per 1% cost, once per art per 6 s).",
    },
    "Dying Wish": {
        "name": "Dying Wish",
        "summary": "At the Down step's last act, every ready art fires.",
    },
    "Words Remain": {
        "name": "Words Remain",
        "summary": "Arts fired via Last Words deal L5 +15.",
    },
    "Lantern of Souls": {
        "name": "Lantern of Souls",
        "summary": "Defeated cultivators grant Soul charges (cap 9); spend them pre-fight for +4% soul damage each.",
    },
    "Lead Gently": {
        "name": "Lead Gently",
        "summary": "While holding 5+ Soul charges, your soul lockout is 0.2 s shorter.",
    },
    "Restless Souls": {
        "name": "Restless Souls",
        "summary": "Defeated creatures grant a Soul charge one time in four.",
    },
    "Return to the Living": {
        "name": "Return to the Living",
        "summary": "Up to twice per fight, rising above 50% health from below 25% grants L5 +30 for 6 s and cleanses 5 debuff stacks.",
    },
    "Climb Out": {
        "name": "Climb Out",
        "summary": "Healing received while below 25% health is 40% stronger.",
    },
    "Shed the Grave": {
        "name": "Shed the Grave",
        "summary": "Triggering Return to the Living also cleanses 1 curse.",
    },
    "Dark Water": {
        "name": "Dark Water",
        "summary": "Your hits carrying Cold and Chaos apply 3 Ice stacks and 3 Poison stacks for 6 pulses each.",
    },
    "Underflow": {
        "name": "Underflow",
        "summary": "Your Cold hits convert 25% of their damage to Chaos.",
    },
    "Drink of the Springs": {
        "name": "Drink of the Springs",
        "summary": "Foes bearing 20+ Ice and 20+ Poison stacks have their linh lực regeneration halved.",
    },
    "One Foot Already Below": {
        "name": "One Foot Already Below",
        "summary": "Each Descend depth grants L5 +8 instead of +6. Closes: Your healing received is -30%.",
    },
    "The Road to the Springs": {
        "name": "The Road to the Springs",
        "summary": "Last Words has no per-art cooldown and costs 1% health per 1% linh lực. Closes: Your max health is 20% lower.",
    },
    "Ninefold Lantern": {
        "name": "Ninefold Lantern",
        "summary": "Soul charges cap at 18 and each spent charge grants +5% soul damage. Closes: Your non-soul hits deal 30% less (L2 -30).",
    },
    "The Springs Run Both Ways": {
        "name": "The Springs Run Both Ways",
        "summary": "Return to the Living triggers whenever you cross 50% health upward with no lower threshold. Closes: Your max health is 20% lower.",
    },
    # 6. hong_tran
    "Coin Is Qi": {
        "name": "Coin Is Qi",
        "summary": "Before a fight, spend spirit stones for L4 +1 per 1% monthly income spent (cap +20).",
    },
    "Good Customer": {
        "name": "Good Customer",
        "summary": "Shops in towns visited three times give -5% prices.",
    },
    "Guild Friend": {
        "name": "Guild Friend",
        "summary": "Missions from mortal guilds pay 20% more.",
    },
    "Bonds of the World": {
        "name": "Bonds of the World",
        "summary": "Each mortal NPC bond kept grants +1% max health and -1 heart demon per event (cap 10).",
    },
    "Letters Home": {
        "name": "Letters Home",
        "summary": "Visiting a bonded NPC once a year removes 10 heart demon.",
    },
    "Help from Friends": {
        "name": "Help from Friends",
        "summary": "Once per season, a bonded NPC gifts an item or rumour.",
    },
    "Insight from Loss": {
        "name": "Insight from Loss",
        "summary": "Each sorrowful event (lost bond, defeat, failed breakthrough) yields comprehension progress alongside heart demon.",
    },
    "Bear It": {
        "name": "Bear It",
        "summary": "Heart demon gained from sorrowful events is reduced by 25%.",
    },
    "Grief Remembered": {
        "name": "Grief Remembered",
        "summary": "Each lost bond grants +0.5% soul resistance permanently (cap +10%).",
    },
    "Mortal Heart": {
        "name": "Mortal Heart",
        "summary": "Heart demon decays 2/month while living in a mortal town, and breakthrough checks gain +1 pp below 20 heart demon.",
    },
    "Home Cooking": {
        "name": "Home Cooking",
        "summary": "Eating in a town before a fight grants +5% max health for that fight.",
    },
    "Ordinary Clothes": {
        "name": "Ordinary Clothes",
        "summary": "Hostile cultivators detect you 20% less often in towns.",
    },
    "Tempered by Red Dust": {
        "name": "Tempered by Red Dust",
        "summary": "For each 10 years lived among mortals in towns, gain +1% max health and +1% comprehension (cap +8%).",
    },
    "Common Sense": {
        "name": "Common Sense",
        "summary": "Event choices requiring wisdom are always unlocked for you.",
    },
    "Quiet Streets": {
        "name": "Quiet Streets",
        "summary": "Heart demon above 50 decays twice as fast while in towns.",
    },
    "Cultivated among Mortals": {
        "name": "Cultivated among Mortals",
        "summary": "Living in a mortal town counts as seclusion cultivation at 80% rate. Closes: You cannot live in a sect or a cave dwelling.",
    },
    "Ten Thousand Fathoms": {
        "name": "Ten Thousand Fathoms",
        "summary": "Coin Is Qi's preparation bonus cap doubles to L4 +40. Closes: Your spirit stones lose 2% a month to living well.",
    },
    "Every Bond a Root": {
        "name": "Every Bond a Root",
        "summary": "Bonds of the World has no cap on counted mortal bonds. Closes: Losing a bond inflicts double heart demon.",
    },
    # 7. huyet
    "Blood Price": {
        "name": "Blood Price",
        "summary": "Below 50% linh lực, pay arts in health (1:1) for L5 +10, dampening health regen by 25 for 5 s.",
    },
    "Clot": {
        "name": "Clot",
        "summary": "Health paid for arts is cushioned over 1 pulse instead of lost instantly.",
    },
    "Blood for Blood": {
        "name": "Blood for Blood",
        "summary": "After paying health for an art, your next hit leeches +3% health.",
    },
    "Haemorrhage": {
        "name": "Haemorrhage",
        "summary": "Your Bleed stacks up to 10 (not 5) and heals you each pulse for 20% of Bleed damage dealt.",
    },
    "Nick": {
        "name": "Nick",
        "summary": "Your Physical crits apply 2 Bleed stacks.",
    },
    "Thin Blood": {
        "name": "Thin Blood",
        "summary": "Targets bearing 5+ Bleed stacks regenerate 25% less health.",
    },
    "Blood Shield": {
        "name": "Blood Shield",
        "summary": "Health spent on arts converts at 30% into a Blood Shield lasting 6 s (up to 15% max health).",
    },
    "Thick Blood": {
        "name": "Thick Blood",
        "summary": "Bleed ticks on you are 40% weaker.",
    },
    "Shield of Life": {
        "name": "Shield of Life",
        "summary": "Heals exceeding 5% max health add 25% of their amount as Blood Shield.",
    },
    "Heart Like a Drum": {
        "name": "Heart Like a Drum",
        "summary": "Gain +1% health regeneration per 1% max health paid for arts in the last 10 s (cap +50%).",
    },
    "Second Heart": {
        "name": "Second Heart",
        "summary": "Your vitality fraction counts 20% higher for starting health.",
    },
    "Red Breath": {
        "name": "Red Breath",
        "summary": "While above 90% health, your hits gain L5 +10.",
    },
    "Awaken the Bloodline": {
        "name": "Awaken the Bloodline",
        "summary": "Each fight won below 30% health adds 1 Blood Purity (cap 100): +0.3% max health and +0.2% attack each.",
    },
    "Blood Remembers": {
        "name": "Blood Remembers",
        "summary": "Winning below 30% health with heart demon under 20 grants +1 extra Blood Purity.",
    },
    "Dragon Blood Trace": {
        "name": "Dragon Blood Trace",
        "summary": "While holding Long Đạo, Blood Purity grows twice as fast.",
    },
    "Life Is the Only Currency": {
        "name": "Life Is the Only Currency",
        "summary": "All arts are paid in health and reserved wards reserve to cap without costing casts. Closes: Your max health is 20% lower and Blood Price's L5 does not apply.",
    },
    "Sea of Blood": {
        "name": "Sea of Blood",
        "summary": "Haemorrhage removes your Bleed stack cap completely. Closes: Your non-Bleed damage deals 30% less (L2 -30).",
    },
    "Crimson Aegis": {
        "name": "Crimson Aegis",
        "summary": "Blood Shield converts 50% of spent health up to 25% max health. Closes: You cannot slot wards in ward slots.",
    },
    "Bloodline Sovereign": {
        "name": "Bloodline Sovereign",
        "summary": "Blood Purity also adds 1:1 to your highest element's stack purity (cap +60). Closes: Your heart demon gain is +25%.",
    },
    # 8. ky_go
    "Answer Move": {
        "name": "Answer Move",
        "summary": "Name one foe art pre-fight; your paired art fires immediately when it fires at 70% damage.",
    },
    "See the Board": {
        "name": "See the Board",
        "summary": "Reveal the foe's slot order and guards before the fight begins.",
    },
    "Forced Move": {
        "name": "Forced Move",
        "summary": "Delay the foe's first art each fight by 0.5 s.",
    },
    "The Opening": {
        "name": "The Opening",
        "summary": "Your first 3 damaging non-talisman arts fire in sequence from 1 s, 0.4 s apart, once per fight.",
    },
    "First Stone": {
        "name": "First Stone",
        "summary": "Your first art in slot order costs zero linh lực on its first firing.",
    },
    "Shape": {
        "name": "Shape",
        "summary": "Arts in slots 1 to 3 deal L2 +8.",
    },
    "Probe and Punish": {
        "name": "Probe and Punish",
        "summary": "When your hit triggers a foe counter, reflect, or thorns, your next art within 2 s gains L5 +30.",
    },
    "Test Move": {
        "name": "Test Move",
        "summary": "Your cheapest slotted art costs 50% less linh lực.",
    },
    "Ko Fight": {
        "name": "Ko Fight",
        "summary": "When the foe reapplies a curse you just cleansed, become immune to it for 2 s.",
    },
    "Sacrifice": {
        "name": "Sacrifice",
        "summary": "Unslot one 6 s+ art at its guard to refund 30% max linh lực and grant other arts +12% damage and -10% cost.",
    },
    "Small Loss": {
        "name": "Small Loss",
        "summary": "A sacrificed art's slot fires your basic attack one extra time.",
    },
    "Living Group": {
        "name": "Living Group",
        "summary": "After a sacrifice, curses on you last 1 pulse less.",
    },
    "Counting": {
        "name": "Counting",
        "summary": "After 20 s, gain L5 +10 per affordable art lead you hold over the foe (cap +40).",
    },
    "Patient Endgame": {
        "name": "Patient Endgame",
        "summary": "After 20 s of fighting, your art costs are 10% lower.",
    },
    "Resign": {
        "name": "Resign",
        "summary": "Once per fight after 20 s, if foe health share is 3x yours, your slotted escape succeeds for certain.",
    },
    "Every Move Was Planned": {
        "name": "Every Move Was Planned",
        "summary": "Set two guards per art and name 2 foe arts with Answer Move. Closes: Your art speed bonuses count at half.",
    },
    "The World in One Game": {
        "name": "The World in One Game",
        "summary": "The Opening fires 5 arts in sequence instead of 3. Closes: After the opening, your arts cost 20% more.",
    },
    "Sacrifice the Dragon": {
        "name": "Sacrifice the Dragon",
        "summary": "Sacrifice may be triggered twice in one fight. Closes: Your max linh lực is -10%.",
    },
    # 9. menh
    "Your Star": {
        "name": "Your Star",
        "summary": "Receive one of 12 Star Signs granting a fixed +8% stat blessing tied to your birth chart.",
    },
    "Lucky Hour": {
        "name": "Lucky Hour",
        "summary": "Breakthroughs attempted during your Star Sign's month gain +1 pp.",
    },
    "Star's Shelter": {
        "name": "Star's Shelter",
        "summary": "The first crit aimed at you each fight is negated into a normal hit.",
    },
    "Favoured by Heaven": {
        "name": "Favoured by Heaven",
        "summary": "Your khí vận fortune's favourable shift on combat rolls is doubled.",
    },
    "Lucky Escape": {
        "name": "Lucky Escape",
        "summary": "Your khí vận fortune also shifts your escape chance upward.",
    },
    "Windfall": {
        "name": "Windfall",
        "summary": "Fights you win yield 10% more spirit stones and materials.",
    },
    "Read the Omens": {
        "name": "Read the Omens",
        "summary": "Once per season, foresee the next world event and choose to meet or avoid it.",
    },
    "Foreknowledge": {
        "name": "Foreknowledge",
        "summary": "At fight start, reveal the foe's guards and art slot order.",
    },
    "Ill Omen Avoided": {
        "name": "Ill Omen Avoided",
        "summary": "The first event each year that would cost lifespan costs half.",
    },
    "Fated Blow": {
        "name": "Fated Blow",
        "summary": "Every 8th hit you land is a guaranteed crit on a deterministic counter.",
    },
    "Fated Dodge": {
        "name": "Fated Dodge",
        "summary": "Every 8th hit aimed at you is evaded on a deterministic counter.",
    },
    "Fate's Margin": {
        "name": "Fate's Margin",
        "summary": "Your Fated counters begin each fight pre-charged at 4.",
    },
    "Ill Star": {
        "name": "Ill Star",
        "summary": "Your hits hex the foe with Ill Star for 3 pulses, shifting its crit, evade, status, and escape rolls downward.",
    },
    "Jinx": {
        "name": "Jinx",
        "summary": "The foe's first status application against you each fight fails.",
    },
    "Bad Luck Spreads": {
        "name": "Bad Luck Spreads",
        "summary": "Your curses gain +10 pp status chance against foes with lower fortune.",
    },
    "The Heavens Bend": {
        "name": "The Heavens Bend",
        "summary": "Convert one chosen chance (crit, evade, or status) into a deterministic counted meter. Closes: Fortune does nothing for you.",
    },
    "Heaven's Secret": {
        "name": "Heaven's Secret",
        "summary": "Read the Omens may be cast once per month instead of once per season. Closes: Each omen read inflicts 3 heart demon.",
    },
    "Child of Fortune": {
        "name": "Child of Fortune",
        "summary": "Fortune's favourable shift on your rolls is tripled. Closes: Your counted chances cannot be used: you live by the roll.",
    },
    "Change Your Star": {
        "name": "Change Your Star",
        "summary": "Claim a second Star Sign blessing alongside your first. Closes: Your fortune is halved.",
    },
    # 10. mi
    "Allure": {
        "name": "Allure",
        "summary": "Foes not above your realm deal 10% less to you, and their crits against you deal 20% less.",
    },
    "Soft Gaze": {
        "name": "Soft Gaze",
        "summary": "The foe's first hit each fight is dampened by 30%.",
    },
    "Captivating": {
        "name": "Captivating",
        "summary": "World events with persuasion paths always unlock one for you.",
    },
    "Turn Enemies": {
        "name": "Turn Enemies",
        "summary": "Once per season, talk down a hostile NPC encounter into neutrality without fighting.",
    },
    "Discount": {
        "name": "Discount",
        "summary": "Enjoy -5% purchase prices at every shop.",
    },
    "Favour Owed": {
        "name": "Favour Owed",
        "summary": "Hostile NPCs you talk down owe you a future favour event.",
    },
    "Enthral": {
        "name": "Enthral",
        "summary": "Your soul hits apply Heavy Breath and Sealed Meridian together as Enthral (6 s reapply lockout).",
    },
    "Lingering Charm": {
        "name": "Lingering Charm",
        "summary": "Enthral curses last 1 pulse longer (clamped 1-5).",
    },
    "Charmed Wound": {
        "name": "Charmed Wound",
        "summary": "Your hits against an Enthralled foe leech 3% health.",
    },
    "Fox Fire": {
        "name": "Fox Fire",
        "summary": "Your Fire arts gain an added Soul part equal to 15% of their damage (sharing soul lockout).",
    },
    "Fox Light": {
        "name": "Fox Light",
        "summary": "Every 4th Fire hit applies 1 Slackened Soul stack.",
    },
    "Nine Lives": {
        "name": "Nine Lives",
        "summary": "Once per fight, refuse Down at 1 health.",
    },
    "One Glance Topples a City": {
        "name": "One Glance Topples a City",
        "summary": "At fight start, Enthral the foe for 3 s and delay its first art by 1 s.",
    },
    "Second Glance": {
        "name": "Second Glance",
        "summary": "Your opening Enthral lasts 1 s longer.",
    },
    "Look Away": {
        "name": "Look Away",
        "summary": "While Enthralled, the foe cannot land critical hits.",
    },
    "No One Will Strike You": {
        "name": "No One Will Strike You",
        "summary": "Enthral's reapply lockout halves to 3 s. Closes: Your own hits deal 30% less (L2 -30).",
    },
    "Nine-Tailed Fox": {
        "name": "Nine-Tailed Fox",
        "summary": "Fox Fire's added Soul part rises to 30%. Closes: You cannot slot soul arts.",
    },
    "City-Toppling Beauty": {
        "name": "City-Toppling Beauty",
        "summary": "Allure also dampens foes one realm above you. Closes: Rivals' grudges against you are doubled.",
    },
    # 11. nhan
    "Patience": {
        "name": "Patience",
        "summary": "Past 15 s, gain L5 +2 per second (cap +60); before 15 s, your hits deal 15% less.",
    },
    "Patient Start": {
        "name": "Patient Start",
        "summary": "During the first 15 s, damage you take is dampened by 15%.",
    },
    "Outlast": {
        "name": "Outlast",
        "summary": "After 45 s of fight, gain +30% regeneration to both pools.",
    },
    "Endured Strength": {
        "name": "Endured Strength",
        "summary": "Store 20% of health damage taken (cap 50% max health); each art spends up to 5% for up to L5 +25.",
    },
    "Bite the Lip": {
        "name": "Bite the Lip",
        "summary": "The first 3 hits against you each fight are dampened by 15%.",
    },
    "Overflow of Pain": {
        "name": "Overflow of Pain",
        "summary": "When your Endured Strength store is full, your basic attack spends from it too.",
    },
    "Iron Will": {
        "name": "Iron Will",
        "summary": "Each curse placed on you adds 3% max health to Endured Strength (or heals 2% without it).",
    },
    "Shrug": {
        "name": "Shrug",
        "summary": "Curses on you last 1 pulse less (clamped 1-5).",
    },
    "Will Holds": {
        "name": "Will Holds",
        "summary": "Fear and Charm effects on you are refused.",
    },
    "Last Stand": {
        "name": "Last Stand",
        "summary": "Once per fight below 20% health, release your entire store as a Force trigger and gain half as body shield.",
    },
    "Dig In": {
        "name": "Dig In",
        "summary": "While below 30% health, gain +20 block rating.",
    },
    "Stand Until Dawn": {
        "name": "Stand Until Dawn",
        "summary": "After Last Stand triggers, double your health regeneration for 6 s.",
    },
    "Slow Burn": {
        "name": "Slow Burn",
        "summary": "Each pulse adds +0.01 pp flat health regeneration for the fight (cap +0.6 pp).",
    },
    "Warm Coals": {
        "name": "Warm Coals",
        "summary": "Begin each fight with +20% health regeneration from Slow Burn.",
    },
    "Never Out": {
        "name": "Never Out",
        "summary": "Stagnation cannot reduce regeneration gained from Slow Burn.",
    },
    "Whoever Lasts, Wins": {
        "name": "Whoever Lasts, Wins",
        "summary": "Patience has no cap and begins scaling from 10 s instead of 15 s. Closes: Before 10 s, your hits deal 40% less.",
    },
    "Endure a Moment": {
        "name": "Endure a Moment",
        "summary": "Endured Strength stores 40% of damage taken up to 100% of max health. Closes: Your ward strength is halved.",
    },
    "Wind and Waves Fall Still": {
        "name": "Wind and Waves Fall Still",
        "summary": "Slow Burn adds +0.02 pp flat health regeneration per pulse (cap +1.0 pp). Closes: Your hits deal 20% less (L2 -20).",
    },
    # 12. phong
    "Over the Limit": {
        "name": "Over the Limit",
        "summary": "Art speed clipped by cooldown_min converts to L5 +1 per 10% clipped (cap +40).",
    },
    "Quickening": {
        "name": "Quickening",
        "summary": "Each art you fire grants 1 Wind buff stack for 4 pulses.",
    },
    "Second Wind": {
        "name": "Second Wind",
        "summary": "When linh lực falls below 25%, spend half your Wind stacks to restore 0.5% max linh lực each.",
    },
    "Leaf in the Wind": {
        "name": "Leaf in the Wind",
        "summary": "Each hit you evade grants 2 Wind buff stacks for 6 pulses and restores 0.4% max linh lực.",
    },
    "Slip": {
        "name": "Slip",
        "summary": "After you evade a hit, your next hit cannot be evaded.",
    },
    "Light Body": {
        "name": "Light Body",
        "summary": "Gain +1 pp evade per 10 Wind buff stacks held (cap +6).",
    },
    "A Thousand Cuts": {
        "name": "A Thousand Cuts",
        "summary": "Quick-tagged Wind arts apply 1 Bleed and 1 Wind debuff stack (4 pulses); Bleed stacks up to 8.",
    },
    "Wind Shear": {
        "name": "Wind Shear",
        "summary": "Your Physical hits deal L5 +12 to a foe that has evaded you this fight.",
    },
    "Cutting Air": {
        "name": "Cutting Air",
        "summary": "Your basic attack applies 1 Wind debuff stack for 4 pulses.",
    },
    "Speed Is Lightning": {
        "name": "Speed Is Lightning",
        "summary": "Each Wind buff stack you hold also counts as 0.5 Thunder buff stacks for crit chance and accuracy.",
    },
    "Downburst": {
        "name": "Downburst",
        "summary": "When your art lands a crit, gain 2 Wind buff stacks for 4 pulses.",
    },
    "Eye of Calm": {
        "name": "Eye of Calm",
        "summary": "While holding 30+ Wind buff stacks, 15% of your evade also applies to ticks.",
    },
    "Never in One Place": {
        "name": "Never in One Place",
        "summary": "Your escape art has zero channel time and fires instantly at its guard; if it fails, its cooldown halves.",
    },
    "Wind at the Back": {
        "name": "Wind at the Back",
        "summary": "Fights ended by fleeing do not count as defeats for heart demon.",
    },
    "Weather Sense": {
        "name": "Weather Sense",
        "summary": "Storm travel events unlock an extra choice for you.",
    },
    "Flowing Wind": {
        "name": "Flowing Wind",
        "summary": "Each 1 pp of evade above evade_cap converts into +2 block rating. Closes: Your max health is 30% lower.",
    },
    "The Wind Has No Floor": {
        "name": "The Wind Has No Floor",
        "summary": "Your cooldown_min is 20% lower. Closes: Your arts cost 40% more.",
    },
    "Ten Thousand Blades": {
        "name": "Ten Thousand Blades",
        "summary": "Your quick arts strike twice at 50% damage each per firing. Closes: Your slow arts cannot be slotted.",
    },
    "Clear Breeze": {
        "name": "Clear Breeze",
        "summary": "Your Wind buff stacks never expire while you have evaded in the last 4 s. Closes: You cannot slot a ward with a block payload.",
    },
}


def _normalize_dict(d: dict[str, dict[str, str]]) -> dict[str, dict[str, str]]:
    return {
        unicodedata.normalize("NFC", k): {
            "name": unicodedata.normalize("NFC", v["name"]),
            "summary": unicodedata.normalize("NFC", v["summary"]),
        }
        for k, v in d.items()
    }


L10N_VI_EFFECTS = _normalize_dict(L10N_VI_EFFECTS)
L10N_EN_EFFECTS = _normalize_dict(L10N_EN_EFFECTS)
