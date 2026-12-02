#!/usr/bin/env python3
"""Wave 6 combat_effects localization dictionaries (277 effects: cot through xa).

Exports:
  - L10N_VI_EFFECTS: dict[str, dict[str, str]]
  - L10N_EN_EFFECTS: dict[str, dict[str, str]]
"""
from __future__ import annotations

L10N_VI_EFFECTS: dict[str, dict[str, str]] = {
    # --- 1. Cốt Đạo (cot) ---
    "Bone Plates": {
        "name": "Cốt Phiến",
        "summary": "Hộ thể cương khí tách thành 5 Phiến tự tái tạo; mỗi đòn đánh chỉ phá tối đa một Phiến, tái tạo mỗi 4 giây.",
    },
    "Calcify": {
        "name": "Vôi Hóa",
        "summary": "Kháng Hỗn Độn của ngươi tăng +10 mỗi Phiến còn nguyên vẹn.",
    },
    "Splintered Plate": {
        "name": "Phiến Vỡ",
        "summary": "Khi một Phiến vỡ, gây 1% sinh lực tối đa thành sát thương Vật Lý lên kẻ tấn công.",
    },
    "Draw the Bone": {
        "name": "Rút Cốt",
        "summary": "Mỗi chiêu thức Vật Lý tiêu hao 2% sinh lực tối đa trong suốt trận để gây L5 +25.",
    },
    "Bone Shard": {
        "name": "Mảnh Cốt",
        "summary": "Đòn bạo kích Vật Lý của ngươi gây 1 tầng Chảy Máu.",
    },
    "Hollow Bones": {
        "name": "Xương Rỗng",
        "summary": "Mỗi 10% sinh lực tối đa tiêu hao cho Rút Cốt tăng +2% tốc độ chiêu thức.",
    },
    "Marrow Spring": {
        "name": "Tủy Tuyền",
        "summary": "Mỗi Phiến vỡ tái tạo lại hồi cho ngươi 2% sinh lực tối đa.",
    },
    "Knit": {
        "name": "Liền Xương",
        "summary": "Hộ thể cương khí hồi 1% sinh lực tối đa mỗi nhịp khi ngươi không trúng đòn.",
    },
    "Bone Deep": {
        "name": "Thấu Xương",
        "summary": "Sát thương theo nhịp của Chảy Máu lên ngươi yếu đi 50%.",
    },
    "Bone Wall": {
        "name": "Tường Cốt",
        "summary": "Cốt nô đồng hành của ngươi hứng chịu 20% mỗi đòn đánh tới, đổi lấy tỉ lệ uy lực (tối thiểu 50%).",
    },
    "Reassemble": {
        "name": "Ráp Lại",
        "summary": "Tỉ lệ uy lực của đồng hành hồi phục 1% mỗi giây.",
    },
    "Bone Toss": {
        "name": "Ném Xương",
        "summary": "Đòn đánh của đồng hành gây 1 tầng suy yếu hệ Kim trong 4 nhịp.",
    },
    "Skull Ward": {
        "name": "Sọ Hộ",
        "summary": "Hộ thể cương khí cũng chặn đòn Thần Hồn ở mức 30% giá trị, trong khi Phiến tái tạo chậm hơn 1 giây.",
    },
    "Hard Head": {
        "name": "Cứng Đầu",
        "summary": "Hiệu ứng Hồn Tán lên ngươi giảm một nửa.",
    },
    "Grinning Skull": {
        "name": "Sọ Cười",
        "summary": "Khi một đòn Thần Hồn phá vỡ hộ thể cương khí, gây Hồn Tán lên kẻ tấn công.",
    },
    "Strength from the Inside Out": {
        "name": "Nội Cốt Ngoại Giáp",
        "summary": "Cốt Phiến tái tạo sau 2 giây thay vì 4 giây. Đánh đổi: Cường độ hộ thuẫn của ngươi giảm một nửa.",
    },
    "White Bone Demon": {
        "name": "Bạch Cốt Ma",
        "summary": "Rút Cốt tiêu hao 4% sinh lực tối đa mỗi chiêu thức và ban L5 +40. Đánh đổi: Hồi phục sinh lực của ngươi bằng 0.",
    },
    "Bones of the Ancients": {
        "name": "Cổ Cốt",
        "summary": "Phiến tái tạo sớm hơn 1 giây mỗi 20 căn cốt trên 30 (tối thiểu 2 giây). Đánh đổi: Tốc độ chiêu thức của ngươi giảm 25%.",
    },
    "Bone Legion": {
        "name": "Cốt Quân",
        "summary": "Tường Cốt hứng chịu 35% đòn đánh tới và mức uy lực tối thiểu tăng lên 70%. Đánh đổi: Không thể gắn hộ thuẫn vào ô chiêu thức.",
    },

    # --- 2. Đại Đạo (dai) ---
    "The Great Way Is Simple": {
        "name": "Đại Đạo Chí Giản",
        "summary": "Mỗi ô chiêu thức trống ban L5 +10 (tối đa +40) và giảm 5% tiêu hao chiêu thức.",
    },
    "Quiet Room": {
        "name": "Phòng Trống",
        "summary": "Khi có từ 2 ô chiêu thức trống trở lên, tăng +10% tốc độ hồi linh lực.",
    },
    "Nothing Extra": {
        "name": "Không Thừa",
        "summary": "Các chiêu thức không kèm hiệu ứng phụ gây L5 +8.",
    },
    "One Art, One Ward": {
        "name": "Nhất Chiêu Nhất Hộ",
        "summary": "Khi chỉ gắn đúng một chiêu thức gây sát thương và một hộ thuẫn, chiêu thức gây L5 +35 và hộ thuẫn mạnh hơn 35%.",
    },
    "Single Focus": {
        "name": "Chuyên Nhất",
        "summary": "Thời gian hồi của chiêu thức duy nhất ngắn hơn 10%.",
    },
    "Single Guard": {
        "name": "Hộ Nhất",
        "summary": "Hộ thuẫn duy nhất của ngươi tiêu hao ít hơn 20%.",
    },
    "Letting Go": {
        "name": "Xả Bỏ",
        "summary": "Tăng +4% cho các dòng chỉ số của Đạo này với mỗi ô Đạo chưa lĩnh ngộ và +3% sinh lực tối đa với mỗi ô pháp bảo trống.",
    },
    "Few Things": {
        "name": "Ít Đồ",
        "summary": "Khi trang bị từ 2 pháp bảo trở xuống, chiêu thức của ngươi tiêu hao ít hơn 10%.",
    },
    "One Technique": {
        "name": "Nhất Pháp",
        "summary": "Khi không dùng công pháp phụ trợ, tăng +8% phần thưởng của công pháp chính.",
    },
    "Return to the True": {
        "name": "Phản Phác Quy Chân",
        "summary": "Đòn đánh của ngươi bỏ qua giảm sát thương Vật Lý của Thổ và giảm sát thương nhận vào của địch.",
    },
    "Plain Hit": {
        "name": "Đòn Mộc",
        "summary": "Đòn đánh thường của ngươi bỏ qua 15 điểm kháng.",
    },
    "No Tricks": {
        "name": "Không Mánh",
        "summary": "Thế thân và huyễn ảnh không hấp thụ đòn đánh của ngươi.",
    },
    "No Forms Beat All Forms": {
        "name": "Vô Chiêu Thắng Hữu Chiêu",
        "summary": "Khi không gắn chiêu thức gây sát thương, đòn đánh thường gây L5 +50 và hồi chiêu ngắn hơn 20%.",
    },
    "Ordinary Hand": {
        "name": "Tay Thường",
        "summary": "Đòn đánh thường nhận +5 điểm tỉ lệ bạo kích.",
    },
    "Flowing Form": {
        "name": "Chiêu Theo Thế",
        "summary": "Mỗi đòn đánh thường trúng đích tăng +1% sát thương đòn đánh thường trong suốt trận (tối đa +30%).",
    },
    "Less Is Everything": {
        "name": "Thiểu Tức Đa",
        "summary": "Đại Đạo Chí Giản ban L5 +15 mỗi ô trống (tối đa +60). Đánh đổi: Chỉ được gắn tối đa 2 chiêu thức.",
    },
    "The One": {
        "name": "Duy Nhất",
        "summary": "Nhất Chiêu Nhất Hộ tăng lên L5 +60 và +60% cường độ hộ thuẫn. Đánh đổi: Chỉ được gắn một chiêu thức và một hộ thuẫn, không gì khác (không phù chú, không độn thuật).",
    },
    "No Forms": {
        "name": "Vô Chiêu",
        "summary": "Đòn đánh thường của ngươi được tính là mọi nhãn thức cho các biến đổi. Đánh đổi: Không thể gắn chiêu thức gây sát thương hoặc phù chú, và hồi chiêu đòn đánh thường dài hơn 20%.",
    },
    "Return to Simplicity": {
        "name": "Đại Giản",
        "summary": "Các phần thưởng của Xả Bỏ tăng gấp đôi. Đánh đổi: Chỉ có thể giữ tối đa 2 Đạo.",
    },

    # --- 3. Diệt Đạo (diet) ---
    "Ruin": {
        "name": "Hủy Diệt",
        "summary": "Đòn đánh của ngươi gây L5 +8 với mỗi loại sát thương khác nhau đã gây lên mục tiêu trong trận (tối đa +32).",
    },
    "Crack": {
        "name": "Nứt",
        "summary": "Đòn bạo kích của ngươi gây Phá Giáp.",
    },
    "Broken Things": {
        "name": "Vật Vỡ",
        "summary": "Đòn đánh của ngươi gây L5 +12 lên mục tiêu đã vỡ toàn bộ khiên hộ thuẫn.",
    },
    "Shatter Every Guard": {
        "name": "Phá Vạn Giáp",
        "summary": "Phá Giáp ngươi gây ra có thể duy trì đồng thời một đợt cho mỗi loại sát thương.",
    },
    "Weak Point": {
        "name": "Điểm Yếu",
        "summary": "Đòn đánh đầu tiên mỗi trận của ngươi gây Phá Giáp theo loại sát thương lớn nhất của nó.",
    },
    "Brittle Body": {
        "name": "Thân Giòn",
        "summary": "Khả năng đỡ đòn của mục tiêu bị Phá Giáp giảm một nửa trước đòn đánh của ngươi.",
    },
    "Annihilate": {
        "name": "Diệt Tuyệt",
        "summary": "Đòn Hỗn Độn của ngươi nhận L5 +1 mỗi 2% sinh lực tối đa đã mất (tối đa +40).",
    },
    "Unravel": {
        "name": "Tháo Gỡ",
        "summary": "Đòn Hỗn Độn của ngươi xóa 1 tầng cường hóa khỏi địch (mỗi nhịp một lần).",
    },
    "Extinction Touch": {
        "name": "Chạm Diệt",
        "summary": "Đòn đánh thường chuyển hóa 30% sát thương thành Hỗn Độn.",
    },
    "Collapse": {
        "name": "Sụp Đổ",
        "summary": "Phá vỡ 2 khiên hộ thuẫn trong một đòn giúp đòn kế tiếp của ngươi gây L5 +30 và tăng 50% tiêu hao hộ thuẫn kế tiếp của địch.",
    },
    "Momentum of Ruin": {
        "name": "Đà Hủy",
        "summary": "Khi đòn đánh của ngươi phá vỡ một khiên, đòn kế tiếp gây L5 +15.",
    },
    "Aftermath": {
        "name": "Hậu Quả",
        "summary": "Mang sát thương dư từ đòn kết liễu sang trận kế tiếp trong mùa này tối đa thành L5 +20 cho đòn đầu tiên.",
    },
    "Calamity Fuel": {
        "name": "Tai Kiếp Lực",
        "summary": "Sinh lực đã trả cho chiêu thức cộng thêm L5 +2 mỗi 1% sinh lực tối đa đã trả (tối đa +40) vào đòn đánh kế tiếp.",
    },
    "Nothing Spared": {
        "name": "Bất Lưu",
        "summary": "Khi dưới 50% sinh lực, đòn bạo kích của ngươi gây Phá Giáp.",
    },
    "Ruined Vessel": {
        "name": "Hủy Thể",
        "summary": "Khi dưới 50% sinh lực, đòn đánh của ngươi bỏ qua 15 điểm kháng.",
    },
    "Nothing Is Left Standing": {
        "name": "Vạn Vật Quy Hư",
        "summary": "Đòn đánh của ngươi bỏ qua 30% kháng của mục tiêu. Đánh đổi: Ngươi chịu thêm 30% sát thương từ mọi loại.",
    },
    "Silent Extinction": {
        "name": "Tịch Diệt",
        "summary": "Đòn Hỗn Độn của ngươi nhận 50% xuyên khiên hộ thuẫn. Đánh đổi: Ngươi không thể hồi phục linh lực.",
    },
    "The World Ends": {
        "name": "Tận Thế",
        "summary": "Giới hạn của Tai Kiếp Lực tăng lên trần L5 (+100). Đánh đổi: Sinh lực tối đa của ngươi thấp hơn 40%.",
    },
    "Ruin Upon Ruin": {
        "name": "Họa Vô Đơn Chí",
        "summary": "Hủy Diệt tính mỗi loại sát thương hai lần (tối đa +72). Đánh đổi: Ngươi phải gây ít nhất 3 loại sát thương, nếu không đòn đánh yếu đi 30% (L2 -30).",
    },

    # --- 4. Hóa Đạo (hoa_change) ---
    "Beast Form": {
        "name": "Thú Hình",
        "summary": "Ở Thú Hình, hồi chiêu đòn đánh thường giảm 30%, sát thương +40% và mang nhãn thú; không thể thi triển chiêu thức ấn hoặc trận pháp.",
    },
    "Feral": {
        "name": "Hoang Dã",
        "summary": "Ở Thú Hình, nhận +5% hút sinh lực cho đòn đánh thường.",
    },
    "Pounce": {
        "name": "Vồ Mồi",
        "summary": "Khi hóa Thú Hình, đòn đánh thường kế tiếp chắc chắn bạo kích.",
    },
    "Giant Form": {
        "name": "Cự Hình",
        "summary": "Ở Cự Hình, nhận +40% sinh lực tối đa, +40 đỡ đòn và +15% sát thương đòn đánh; tốc độ chiêu thức -30% và né tránh bằng 0.",
    },
    "Grow": {
        "name": "Lớn Lên",
        "summary": "Lần đầu hóa Cự Hình mỗi trận, hồi lại lượng sinh lực tăng thêm.",
    },
    "Stomp": {
        "name": "Dậm",
        "summary": "Khi hóa Cự Hình, làm chậm chiêu thức kế tiếp của địch 0.5 giây.",
    },
    "Small Form": {
        "name": "Tiểu Hình",
        "summary": "Ở Tiểu Hình, nhận +20 điểm né tránh trong khi sinh lực tối đa giảm 30% và sát thương đòn đánh giảm 20%.",
    },
    "Slip Through": {
        "name": "Lách Qua",
        "summary": "Khi hóa Tiểu Hình, giải trừ 1 lời nguyền.",
    },
    "Tiny Bite": {
        "name": "Cắn Nhẹ",
        "summary": "Ở Tiểu Hình, đòn bạo kích của ngươi gây 1 tầng Chảy Máu.",
    },
    "Elemental Form": {
        "name": "Nguyên Tố Hình",
        "summary": "Chuyển hóa 50% sát thương đòn đánh sang hệ cao nhất của ngươi, nhận +60 kháng hệ đó và nhân đôi số tầng cường hóa của nó.",
    },
    "Element Skin": {
        "name": "Da Nguyên Tố",
        "summary": "Khi hóa Nguyên Tố Hình, nhận 10 tầng cường hóa thuộc hệ của nó.",
    },
    "Shifting Element": {
        "name": "Nguyên Tố Đổi",
        "summary": "Ngươi có thể chọn linh căn tinh khiết cao thứ hai cho Nguyên Tố Hình.",
    },
    "Ten Thousand Changes": {
        "name": "Vạn Hóa",
        "summary": "Thiết lập tối đa 3 Hình Thái kèm điều kiện; chuyển đổi mỗi 4 giây một lần, giải trừ 3 tầng suy yếu và nhận L5 +15 trong 1 giây.",
    },
    "Smooth Change": {
        "name": "Biến Mượt",
        "summary": "Lần chuyển Hình Thái đầu tiên mỗi trận bỏ qua thời gian khóa 4 giây.",
    },
    "Memory of Form": {
        "name": "Nhớ Hình",
        "summary": "Mỗi Hình Thái khác nhau đã dùng trong trận tăng +3% sát thương.",
    },
    "Any Shape, Any Answer": {
        "name": "Tùy Cơ Biến Hóa",
        "summary": "Vạn Hóa chứa được 5 Hình Thái và chuyển đổi mỗi 2 giây. Đánh đổi: Sinh lực tối đa của ngươi thấp hơn 20% ở mọi Hình Thái.",
    },
    "True Giant": {
        "name": "Pháp Thiên Tượng Địa",
        "summary": "Cự Hình ban +80% sinh lực tối đa và giảm mức phạt tốc độ chiêu thức còn -15%. Đánh đổi: Ngươi luôn bị khóa trong Cự Hình.",
    },
    "Become the Element": {
        "name": "Hóa Thân Nguyên Tố",
        "summary": "Nguyên Tố Hình chuyển hóa 100% và ban +100 kháng. Đánh đổi: Sát thương từ hệ khắc chế hệ của ngươi gây thêm 50% sát thương lên ngươi.",
    },

    # --- 5. Huyễn Đạo (huyen) ---
    "Mirage": {
        "name": "Ảo Ảnh",
        "summary": "Nhận +1 điểm né tránh mỗi 5% thần thức cao hơn địch (tối đa +15 điểm), không bị ảnh hưởng bởi độ chính xác của địch.",
    },
    "Blurred Shape": {
        "name": "Hình Mờ",
        "summary": "Nhận +4 điểm né tránh trong 10 giây đầu mỗi trận.",
    },
    "Mirage Strike": {
        "name": "Kích Ảo",
        "summary": "Sau khi né tránh, đòn Thần Hồn kế tiếp nhận +5% x_soul.",
    },
    "The Mirror Returns": {
        "name": "Kính Phản",
        "summary": "Phản lại 20% mỗi đòn chiêu thức bị hộ thuẫn của ngươi chặn hoàn toàn về phía kẻ tấn công.",
    },
    "Mirror Ward": {
        "name": "Hộ Gương",
        "summary": "Hộ thuẫn đầu tiên mỗi trận của ngươi mạnh hơn 20%.",
    },
    "Cracked Mirror": {
        "name": "Gương Nứt",
        "summary": "Khi khiên hộ thuẫn của ngươi vỡ, phản lại 50% đòn phá khiên.",
    },
    "Sow Demons": {
        "name": "Gieo Tâm Ma",
        "summary": "Đòn Thần Hồn của ngươi thêm 2 tâm ma chiến đấu cho địch; mỗi 10 điểm gây Trì Hoãn và ban +2% x_soul.",
    },
    "Shared Nightmare": {
        "name": "Ác Mộng Chung",
        "summary": "Hiệu ứng sợ hãi và lời nguyền thần hồn ngươi gây ra kéo dài thêm 1 nhịp.",
    },
    "Reflected Demon": {
        "name": "Ma Phản",
        "summary": "Hiệu ứng tâm ma và lời nguyền mà địch dùng lên ngươi bị phản ngược lại.",
    },
    "Dust in the Eyes": {
        "name": "Bụi Mờ Mắt",
        "summary": "Đòn đánh của ngươi gây 2 tầng suy yếu hệ Thổ trong 4 nhịp và tầng suy yếu hệ Thổ của ngươi mạnh hơn 50%.",
    },
    "Dusty Veil": {
        "name": "Màn Bụi",
        "summary": "Nhận +5 điểm né tránh khi địch mang từ 10 tầng suy yếu hệ Thổ trở lên.",
    },
    "Dust Settles": {
        "name": "Bụi Đọng",
        "summary": "Đợt suy yếu hệ Thổ gây lên địch đang có 10+ tầng kéo dài thêm 1 nhịp.",
    },
    "Moon in Water": {
        "name": "Thủy Trung Nguyệt",
        "summary": "Giữ tối đa 2 Thế Thân hấp thụ đòn chiêu thức gây >= 15% sinh lực tối đa; tái tạo 1 cái mỗi 15 giây.",
    },
    "Ripple Step": {
        "name": "Bước Gợn",
        "summary": "Khi một Thế Thân vỡ, nhận +10 điểm né tránh trong 1 nhịp.",
    },
    "More Moons": {
        "name": "Thêm Trăng",
        "summary": "Thế Thân tái tạo mỗi 6 giây khi thần thức của ngươi vượt trội địch.",
    },
    "The Enemy Fights a Dream": {
        "name": "Địch Chiến Ảo Mộng",
        "summary": "Thế Thân tối đa 3 cái và tái tạo mỗi 12 giây. Đánh đổi: Sinh lực tối đa của ngươi thấp hơn 25%.",
    },
    "Flowers in a Mirror": {
        "name": "Kính Hoa",
        "summary": "Kính Phản phản lại 40% và phản cả đòn đánh thường. Đánh đổi: Chiêu thức của ngươi gây ít hơn 25% sát thương (L2 -25).",
    },
    "A World of Dust": {
        "name": "Trần Thế",
        "summary": "Tầng suy yếu hệ Thổ của ngươi cũng giảm tỉ lệ bạo kích của địch 0.3 điểm mỗi tầng. Đánh đổi: Ngươi không thể bạo kích.",
    },

    # --- 6. Long Đạo (long) ---
    "Dragon Blood": {
        "name": "Long Huyết Thức Tỉnh",
        "summary": "Đòn đánh của ngươi nhận sát thương cố định bằng 0.6% sinh lực tối đa.",
    },
    "Dragon's Girth": {
        "name": "Long Thể",
        "summary": "Nhận +2 đỡ đòn mỗi 10% sinh lực tối đa vượt mức cơ bản của cảnh giới.",
    },
    "Dragon's Vigour": {
        "name": "Long Sinh Lực",
        "summary": "Nhận +1% hồi phục sinh lực mỗi 10% sinh lực tối đa vượt mức cơ bản của cảnh giới.",
    },
    "Dragon Scales": {
        "name": "Long Lân",
        "summary": "Tách hộ thể cương khí thành hai Lân nguyên giá trị (Vật Lý/Kình Lực và Nguyên Tố); một đòn chỉ phá tối đa một Lân.",
    },
    "Polished Scale": {
        "name": "Vảy Bóng",
        "summary": "Lân còn nguyên vẹn chặn thêm 10% sát thương.",
    },
    "The Reverse Scale": {
        "name": "Nghịch Lân",
        "summary": "Khi trúng đòn bạo kích, đòn đánh kế tiếp của ngươi gây L5 +30.",
    },
    "Dragon's Roar": {
        "name": "Long Ngâm",
        "summary": "Ở giây thứ 2 và mỗi 20 giây sau đó, gầm lên để Cấm Ngôn nhãn được gắn nhiều nhất của địch trong 1 nhịp và làm yếu nó 2 nhịp.",
    },
    "Opening Roar": {
        "name": "Hống Mở Màn",
        "summary": "Long Ngâm đầu tiên kích hoạt ở giây thứ 1.",
    },
    "Roar of Kings": {
        "name": "Hống Vương",
        "summary": "Địch cảnh giới thấp hơn bị làm chậm chiêu thức kế tiếp 1 giây sau tiếng gầm.",
    },
    "The Hoard": {
        "name": "Long Tàng",
        "summary": "Nhận +1% uy lực pháp bảo mỗi 10% lượng linh thạch cảnh giới mang theo (tối đa +25%).",
    },
    "Hoarder": {
        "name": "Kẻ Tích Trữ",
        "summary": "Linh thạch ngươi mang theo không thể bị đánh cắp.",
    },
    "Dragon's Greed": {
        "name": "Long Tham",
        "summary": "Gây +10% sát thương lên kẻ địch giàu có hơn.",
    },
    "Call the Rain": {
        "name": "Hô Phong Hoán Vũ",
        "summary": "Đòn Băng ban tầng cường hóa hệ Thủy và đòn Lôi gây suy yếu hệ Lôi; từ 15+ tầng Thủy, Lôi nhận L5 +15.",
    },
    "Rain Cloud": {
        "name": "Mây Mưa",
        "summary": "Bắt đầu mỗi trận với 10 tầng cường hóa hệ Thủy.",
    },
    "Wet Target": {
        "name": "Mục Tiêu Ướt",
        "summary": "Địch đang mang tầng Băng chịu thêm +10% sát thương từ đòn Lôi của ngươi.",
    },
    "The Dragon Wakes": {
        "name": "Long Tỉnh",
        "summary": "Long Huyết Thức Tỉnh tăng theo 1.2% sinh lực tối đa thay vì 0.6%. Đánh đổi: Tốc độ chiêu thức của ngươi giảm 20%.",
    },
    "Ninefold Scales": {
        "name": "Cửu Lân",
        "summary": "Nhận thêm hai Lân che chắn Hỗn Độn (50%) và Thần Hồn (30%). Đánh đổi: Cường độ hộ thuẫn của ngươi giảm một nửa.",
    },
    "Lord of the Four Seas": {
        "name": "Tứ Hải Long Vương",
        "summary": "Hô Phong Hoán Vũ ban L5 +35 và kích hoạt từ 10 tầng Thủy. Đánh đổi: Ngươi không thể gây Thiêu Đốt.",
    },

    # --- 7. Luân Hồi Đạo (luan_hoi) ---
    "The Wheel Turns": {
        "name": "Luân Chuyển",
        "summary": "Mỗi 6 giây xoay vòng qua Lục Đạo (Thiên L5 +20, Tu La +10 điểm bạo kích, Nhân +20% tốc độ, Súc Sinh +40 đỡ đòn, Ngạ Quỷ +3% hút máu, Địa Ngục +40 kháng).",
    },
    "Wheel Spins Faster": {
        "name": "Quay Nhanh",
        "summary": "Bánh xe Luân Hồi chuyển tiếp mỗi 5 giây thay vì 6 giây.",
    },
    "Hold the Path": {
        "name": "Giữ Đạo",
        "summary": "Mỗi trận một lần khi bạo kích, giữ nguyên Đạo hiện tại thêm một lượt.",
    },
    "Memory of Lives": {
        "name": "Túc Tuệ",
        "summary": "Khi lĩnh ngộ Đạo, có thể được gợi ý thêm một Đạo kiếp trước từng giữ làm lựa chọn thứ tư.",
    },
    "Familiar Art": {
        "name": "Chiêu Quen",
        "summary": "Công pháp thuộc loại ngươi từng thông thạo trước đây học nhanh hơn 20%.",
    },
    "Old Enemy": {
        "name": "Cừu Cũ",
        "summary": "Gây L5 +15 lên tu sĩ từng đánh bại ngươi trước đây.",
    },
    "Rebirth": {
        "name": "Tái Sinh",
        "summary": "Mỗi trận một lần từ chối Trọng Thương, đổi sang bộ trang bị thứ hai và hồi 50% sinh lực tối đa.",
    },
    "Shed the Old": {
        "name": "Lột Xác",
        "summary": "Khi tái sinh, giải trừ toàn bộ suy yếu và lời nguyền trên ngươi.",
    },
    "Infant Strength": {
        "name": "Lực Hài Nhi",
        "summary": "Trong 5 giây sau khi Tái Sinh, đòn đánh của ngươi gây L5 +30.",
    },
    "Send On": {
        "name": "Tiễn Đưa",
        "summary": "Đòn Thần Hồn nhận +1% x_soul mỗi 2 điểm phần trăm sinh lực của địch dưới 50% (tối đa +25%).",
    },
    "Calm Passage": {
        "name": "Tĩnh Độ",
        "summary": "Thời gian khóa Thần Hồn của ngươi ngắn hơn 0.2 giây.",
    },
    "Released": {
        "name": "Siêu Thoát",
        "summary": "Địch thuộc loại quỷ hồn và bất tử chịu thêm 20% sát thương từ ngươi.",
    },
    "Walk All Six": {
        "name": "Lục Đạo Hành",
        "summary": "Mỗi Đạo đã đi qua trong trận để lại 30% phần thưởng của nó cho đến hết trận.",
    },
    "Asura's Path": {
        "name": "Đạo Tu La",
        "summary": "Khi ở Đạo Tu La, đòn bạo kích của ngươi gây 2 tầng Chảy Máu.",
    },
    "Hell's Path": {
        "name": "Đạo Địa Ngục",
        "summary": "Khi ở Đạo Địa Ngục, lời nguyền lên ngươi giảm 1 nhịp.",
    },
    "Death Is a Door": {
        "name": "Tử Tức Môn",
        "summary": "Tái Sinh có thể từ chối Trọng Thương hai lần, quay lại bộ trang bị đầu tiên ở lần thứ hai. Đánh đổi: Sinh lực tối đa của ngươi thấp hơn 30%.",
    },
    "Turn the Wheel by Hand": {
        "name": "Thủ Chuyển Luân",
        "summary": "Chọn thứ tự các Đạo của Bánh xe trước trận và bỏ qua một Đạo. Đánh đổi: Bánh xe bị khóa chuyển đổi mỗi 8 giây.",
    },
    "Six Paths as One": {
        "name": "Lục Đạo Quy Nhất",
        "summary": "Lục Đạo Hành giữ lại 50% phần thưởng thay vì 30%. Đánh đổi: Bánh xe xoay mỗi 9 giây.",
    },
    "Eternal Return": {
        "name": "Vĩnh Hồi",
        "summary": "Các đợt cường hóa nguyên tố hết hạn quay lại một lần với nửa kích cỡ thành hệ tương sinh kế tiếp. Đánh đổi: Đợt nguyên tố của ngươi ngắn hơn 30%.",
    },

    # --- 8. Ma Đạo (ma) ---
    "Demon Power": {
        "name": "Ma Lực",
        "summary": "Trả chi phí chiêu thức bằng tâm ma thay cho linh lực (1 tâm ma mỗi 1% linh lực tối đa tiêu hao).",
    },
    "Feed the Demon": {
        "name": "Nuôi Ma",
        "summary": "Mỗi trận thắng cộng thêm 5 tâm ma.",
    },
    "Demon's Breath": {
        "name": "Hơi Ma",
        "summary": "Khi trả chi phí bằng tâm ma, đòn Hỗn Độn của ngươi gây L5 +12.",
    },
    "Blood Sacrifice": {
        "name": "Huyết Tế",
        "summary": "Trước trận dự liệu trước, hiến tế 20% sinh lực, 3 tháng thọ nguyên hoặc một linh thú để nhận L5 +25 suốt trận.",
    },
    "Small Rite": {
        "name": "Tế Nhỏ",
        "summary": "Hiến tế 10% sinh lực khởi đầu ban L5 +12.",
    },
    "Blood Returns": {
        "name": "Máu Trả",
        "summary": "Thắng trận sau khi hiến tế sẽ hồi lại 20% sinh lực sau trận.",
    },
    "Corruption": {
        "name": "Ma Hóa",
        "summary": "Đòn đánh chuyển hóa 30% sang Hỗn Độn và đòn bạo kích Hỗn Độn gây Phá Giáp cùng Héo Úa.",
    },
    "Dark Drink": {
        "name": "Uống Ma",
        "summary": "Đòn Hỗn Độn của ngươi hút 2% sát thương gây ra thành sinh lực.",
    },
    "Spread the Rot": {
        "name": "Lan Mục",
        "summary": "Đòn Hỗn Độn lên địch bị Phá Giáp gây 2 tầng Độc trong 4 nhịp.",
    },
    "Forbidden Arts": {
        "name": "Cấm Thuật",
        "summary": "Chiêu thức mang nhãn cấm thuật giảm 30% giá ngoài chiến đấu và gây L5 +15.",
    },
    "Hidden Practice": {
        "name": "Tu Lén",
        "summary": "Việc dùng cấm thuật chỉ bị ghi nhận nếu địch sống sót.",
    },
    "Damned Anyway": {
        "name": "Đằng Nào Cũng Đọa",
        "summary": "Khi gắn từ 3 cấm thuật trở lên, tăng +10% mọi sát thương.",
    },
    "Demon Body": {
        "name": "Ma Thân",
        "summary": "Hồi phục sinh lực giảm còn một phần tư, nhưng hút máu tăng gấp ba và tính cả sát thương theo nhịp.",
    },
    "Demon Hide": {
        "name": "Da Ma",
        "summary": "Sát thương Hỗn Độn nhận vào giảm 20%.",
    },
    "Monstrous": {
        "name": "Quái Dị",
        "summary": "Chịu ít hơn 15% sát thương Hỗn Độn và Băng, nhưng chịu thêm 20% sát thương Quang.",
    },
    "Embrace the Demon": {
        "name": "Nhập Ma",
        "summary": "Ma Lực chỉ tốn nửa tâm ma và không bao giờ gây tẩu hỏa nhập ma. Đánh đổi: Tâm ma không tự tiêu giảm và chính phái từ chối giao dịch với ngươi.",
    },
    "Heavenly Demon": {
        "name": "Thiên Ma",
        "summary": "Ma Hóa chuyển hóa 50% sang Hỗn Độn và đòn bạo kích của nó gây thêm Hồn Tán. Đánh đổi: Ngươi chịu thêm 30% sát thương Quang.",
    },
    "The Price Is Paid Later": {
        "name": "Hậu Trả",
        "summary": "Huyết Tế có thể dâng hai lễ vật trước trận. Đánh đổi: Mỗi trận có hiến tế tiêu tốn thêm 1 tháng thọ nguyên, bất kể thắng thua.",
    },

    # --- 9. Ngũ Hành Đạo (ngu_hanh) ---
    "Mother Feeds Child": {
        "name": "Mẫu Dưỡng Tử",
        "summary": "Thi triển chiêu thức ngay sau hệ tương sinh của nó ban L5 +25 và giảm 25% tiêu hao.",
    },
    "The Cycle Turns": {
        "name": "Luân Hồi Ngũ Khí",
        "summary": "Mỗi chiêu thức thi triển ban 2 tầng cường hóa của hệ tương sinh kế tiếp trong 6 nhịp.",
    },
    "Child Returns": {
        "name": "Tử Phản Mẫu",
        "summary": "Thi triển ba chiêu thức theo thứ tự tương sinh trong 4 giây hồi lại 6% linh lực tối đa.",
    },
    "Overcome": {
        "name": "Khắc Chế",
        "summary": "Đòn nguyên tố xóa 2 tầng cường hóa bị khắc (1 lần/nhịp) và gây L5 +3 mỗi tầng đã xóa trong 3 giây (tối đa +30).",
    },
    "Know the Enemy": {
        "name": "Tri Khắc",
        "summary": "Khi vào trận, chiêu thức hệ khắc chế của ngươi sẵn sàng với nửa thời gian hồi.",
    },
    "Turned Against": {
        "name": "Phản Khắc",
        "summary": "Sát thương từ hệ khắc chế linh căn cao nhất của ngươi bị giảm 10%.",
    },
    "Balance": {
        "name": "Quân Bình",
        "summary": "Đòn đánh nhận L5 +8 mỗi tầng ở đống cường hóa ngũ hành thấp nhất của ngươi (tối đa +40).",
    },
    "Even Breath": {
        "name": "Hơi Đều",
        "summary": "Khi đang giữ tầng cường hóa của cả năm hành, hồi phục cả hai bể nhanh hơn 25%.",
    },
    "Fill the Gap": {
        "name": "Lấp Chỗ Trống",
        "summary": "Mỗi nhịp, nhận 1 tầng cường hóa của hành cơ bản thấp nhất.",
    },
    "Five Turning": {
        "name": "Ngũ Hành Luân Chuyển",
        "summary": "Một chiêu thức được chọn xoay vòng hệ và loại sát thương theo chu kỳ tương sinh sau mỗi lần thi triển.",
    },
    "Colour Change": {
        "name": "Đổi Sắc",
        "summary": "Mỗi lần xoay vòng hệ ban 3 tầng cường hóa của hệ mới.",
    },
    "Full Turn": {
        "name": "Trọn Vòng",
        "summary": "Mỗi lần thi triển thứ 5 của chiêu thức xoay vòng gây L5 +40.",
    },
    "Harmony": {
        "name": "Hòa Hợp",
        "summary": "Cặp tầng cường hóa nguyên tố tương sinh đều mạnh hơn 25% khi cùng được giữ.",
    },
    "Two as One": {
        "name": "Song Hợp",
        "summary": "Chiêu thức song hệ ban tầng cường hóa của cả hai hệ.",
    },
    "Harmonious Root": {
        "name": "Linh Căn Hòa",
        "summary": "Hệ có độ tinh khiết thấp nhất được tính +10 độ tinh khiết cho hiệu ứng tầng.",
    },
    "All Five Turn as One": {
        "name": "Ngũ Hành Hợp Nhất",
        "summary": "Mỗi chiêu thức ban 1 tầng cường hóa của hệ con và chiêu kế tiếp luôn tính là hệ con. Đánh đổi: Số tầng của bất kỳ một hệ nào không vượt quá 12.",
    },
    "The Wheel Without End": {
        "name": "Luân Bất Tận",
        "summary": "Mẫu Dưỡng Tử kích hoạt nếu hệ tương sinh đã thi triển trong vòng 4 giây bất kể chiêu xen giữa. Đánh đổi: Chiêu thức cùng hệ liên tiếp tốn thêm 50%.",
    },
    "Overcoming Heaven": {
        "name": "Khắc Thiên",
        "summary": "Khắc Chế xóa 5 tầng và ban cho ngươi 5 tầng cường hóa của hệ khắc chế. Đánh đổi: Chiêu thức của ngươi không thể gây tầng suy yếu.",
    },
    "Five Phases Body": {
        "name": "Ngũ Hành Thể",
        "summary": "Vòng xoay Ngũ Hành Luân Chuyển áp dụng cho mọi chiêu thức ngươi gắn. Đánh đổi: Chỉ được gắn tối đa 3 chiêu thức.",
    },

    # --- 10. Nho Đạo (nho) ---
    "Vast Righteousness": {
        "name": "Hạo Nhiên Chính Khí",
        "summary": "Chính Khí (0-100) tích lũy từ các trận chính nghĩa giúp đòn Quang và Kình Lực nhận L5 +1 mỗi 4 điểm.",
    },
    "Just Cause": {
        "name": "Chính Danh",
        "summary": "Gây +10% sát thương trong những trận mà địch ra tay trước.",
    },
    "Shame the Wicked": {
        "name": "Làm Nhục Kẻ Ác",
        "summary": "Kẻ địch ma đạo gây ít hơn 10% sát thương lên ngươi.",
    },
    "Written Art": {
        "name": "Văn Chiêu",
        "summary": "Đề tự một chiêu thức trước trận dự liệu để tăng +10% sát thương mỗi mùa đã đề tự (tối đa +30%).",
    },
    "Practised Character": {
        "name": "Chữ Luyện",
        "summary": "Lần thi triển đầu tiên của chiêu thức đã đề tự đến sớm hơn 1 giây.",
    },
    "Ink on the Blade": {
        "name": "Mực Trên Lưỡi",
        "summary": "Chiêu thức đã đề tự gây Lộ Điểm Yếu ngay ở đòn đánh đầu tiên.",
    },
    "The Rite of Combat": {
        "name": "Lễ Chiến",
        "summary": "Trong các trận quyết đấu và khiêu chiến dự liệu trước, nhận +10% sát thương và +10% kháng suốt trận.",
    },
    "Courtesy": {
        "name": "Lễ Độ",
        "summary": "Từ chối lời thách đấu của NPC mà không mất danh vọng.",
    },
    "Order in Chaos": {
        "name": "Trật Tự Giữa Hỗn Loạn",
        "summary": "Trong các trận phục kích, lời nguyền lên ngươi giảm 1 nhịp.",
    },
    "Learning Without End": {
        "name": "Học Vô Bờ Bến",
        "summary": "Nhận +5% ngộ tính mỗi Đạo khác đang giữ (tối đa +15%).",
    },
    "Diligent": {
        "name": "Cần Cù",
        "summary": "Tiến độ bế quan tu luyện +3%.",
    },
    "Read Widely": {
        "name": "Đọc Rộng",
        "summary": "Học công pháp vượt một bậc so với cấp bậc tông môn thông qua nhiệm vụ.",
    },
    "Command": {
        "name": "Hiệu Lệnh",
        "summary": "Mỗi 12 giây, phát ra Hiệu Lệnh làm chậm chiêu thức sẵn sàng kế tiếp của địch tối đa 2 giây.",
    },
    "Halt": {
        "name": "Dừng",
        "summary": "Hiệu Lệnh đầu tiên kích hoạt ở giây thứ 3.",
    },
    "Silence the Unjust": {
        "name": "Bịt Miệng Kẻ Bất Nghĩa",
        "summary": "Cấm Ngôn của ngươi kéo dài thêm 1 nhịp trước kẻ địch ma đạo.",
    },
    "The Pen Cuts Deeper": {
        "name": "Bút Sắc Hơn Kiếm",
        "summary": "Văn Chiêu có thể đề tự 2 chiêu thức với giới hạn +50%. Đánh đổi: Các chiêu thức chưa đề tự gây ít hơn 20% sát thương (L2 -20).",
    },
    "Boundless Righteousness": {
        "name": "Hạo Nhiên",
        "summary": "Hạo Nhiên Chính Khí ban L5 +1 mỗi 2 điểm Chính Khí. Đánh đổi: Mỗi trận phi nghĩa tiêu hao 20 Chính Khí.",
    },
    "Words Bind Heaven": {
        "name": "Ngôn Xuất Pháp Tùy",
        "summary": "Hiệu Lệnh kích hoạt mỗi 8 giây thay vì 12 giây. Đánh đổi: Đòn đánh của ngươi gây ít hơn 25% sát thương (L2 -25).",
    },

    # --- 11. Phân Thân Đạo (phan_than) ---
    "Split Self": {
        "name": "Phân Thân Thuật",
        "summary": "Triệu hồi một Phân Thân đồng hành sao chép chiêu thức gây sát thương đầu tiên với hồi chiêu 1.5x và không tốn tài nguyên.",
    },
    "Quick Split": {
        "name": "Phân Nhanh",
        "summary": "Lần thi triển đầu tiên của Phân Thân đến ở nửa thời gian hồi.",
    },
    "Clone Swap": {
        "name": "Hoán Thân",
        "summary": "Mỗi trận một lần, chuyển hướng một đòn đánh tới sang Phân Thân của ngươi.",
    },
    "Split the Blow": {
        "name": "Phân Kích",
        "summary": "Khi còn Huyễn Ảnh (khởi đầu 3, tái tạo mỗi 6 giây), 25% mỗi đòn đánh tới bị phân tán vô hại.",
    },
    "Image Start": {
        "name": "Ảnh Đầu",
        "summary": "Bắt đầu mỗi trận với thêm 1 Huyễn Ảnh.",
    },
    "Shattered Image": {
        "name": "Ảnh Vỡ",
        "summary": "Khi mất một Huyễn Ảnh, nhận +5 điểm né tránh trong 1 nhịp.",
    },
    "Avatar": {
        "name": "Hóa Thân",
        "summary": "Một Hóa Thân tu luyện tại gia trong khi ngươi du ngoạn, ban 30% tiến độ bế quan trong các mùa du lịch.",
    },
    "Avatar Watch": {
        "name": "Thân Canh",
        "summary": "Hóa Thân canh giữ động phủ của ngươi trước các sự kiện.",
    },
    "Swap Home": {
        "name": "Đổi Về",
        "summary": "Mỗi năm một lần, hoán đổi vị trí với Hóa Thân để trở về nhà ngay lập tức.",
    },
    "Shared Mind": {
        "name": "Đồng Tâm",
        "summary": "Nếu chiêu thức gây sát thương đầu tiên là chiêu Thần Hồn, bản sao của Phân Thân dùng thời gian khóa Thần Hồn riêng.",
    },
    "Shared Sight": {
        "name": "Cùng Nhìn",
        "summary": "Mỗi đòn thứ 4 của Phân Thân gây Hồn Tán.",
    },
    "Mind Link": {
        "name": "Liên Tâm",
        "summary": "Tỉ lệ uy lực của Phân Thân tăng thêm +3%.",
    },
    "Many Hands": {
        "name": "Thiên Thủ",
        "summary": "Nhận +1 ô chiêu thức (ô thưởng hiếm có một lần).",
    },
    "Handy": {
        "name": "Khéo Tay",
        "summary": "Các chiêu thức từ ô thứ 4 trở đi tiêu hao ít hơn 10%.",
    },
    "All Hands": {
        "name": "Mọi Tay",
        "summary": "Khi toàn bộ ô chiêu thức đều được lấp đầy, nhận +5% tốc độ chiêu thức.",
    },
    "There Are Three of You": {
        "name": "Nhất Khí Hóa Tam Thanh",
        "summary": "Duy trì 2 Phân Thân sao chép hai chiêu thức gây sát thương đầu tiên trong giới hạn đồng hành chung. Đánh đổi: Không thể mang thêm đồng hành nào khác và sinh lực tối đa thấp hơn 20%.",
    },
    "Hall of Mirrors": {
        "name": "Kính Điện",
        "summary": "Phân Kích phân tán 40% mỗi đòn và Huyễn Ảnh tái tạo mỗi 4 giây. Đánh đổi: Đòn đánh của ngươi gây ít hơn 20% sát thương (L2 -20).",
    },
    "The Avatar Walks": {
        "name": "Hóa Thân Hành Thế",
        "summary": "Hóa Thân của ngươi nắm giữ một Đạo thứ năm riêng biệt. Đánh đổi: Đạo của Hóa Thân chỉ tính 50% cho các dòng chỉ số.",
    },

    # --- 12. Thần Đạo (than) ---
    "Burn Incense Before the Tablet": {
        "name": "Thắp Hương",
        "summary": "Trước trận dự liệu trước, tiêu Hương Hỏa để nhận L5 +5 mỗi 10 Hương Hỏa (tối đa +40).",
    },
    "Small Offering": {
        "name": "Lễ Mọn",
        "summary": "Bắt đầu mỗi trận với hộ thể cương khí bằng 3% sinh lực tối đa mỗi miếu sở hữu (tối đa 15%).",
    },
    "Name Remembered": {
        "name": "Danh Được Nhớ",
        "summary": "Danh vọng của ngươi suy giảm chậm hơn một nửa.",
    },
    "Incense from Shrines": {
        "name": "Hương Hỏa Miếu",
        "summary": "Mỗi miếu ngươi sở hữu sinh ra Hương Hỏa theo mùa tỉ lệ với dân số vùng.",
    },
    "Temple Fair": {
        "name": "Hội Chùa",
        "summary": "Các tháng lễ hội nhân đôi sản lượng Hương Hỏa từ miếu.",
    },
    "Offerings": {
        "name": "Cúng Phẩm",
        "summary": "Hương Hỏa có thể dùng thay linh thạch với tỉ lệ khiêm tốn.",
    },
    "Holy Ground": {
        "name": "Thánh Địa",
        "summary": "Chiến đấu tại vùng có miếu của ngươi được tính là sân nhà và ban +15% cường độ hộ thuẫn.",
    },
    "Build a Shrine": {
        "name": "Lập Miếu",
        "summary": "Xây dựng một ngôi miếu tại bất kỳ vùng nào ngươi đã hoàn thành nhiệm vụ.",
    },
    "Shrine Ward": {
        "name": "Hộ Miếu",
        "summary": "Các sự kiện từ NPC dưới cảnh giới của ngươi không thể xâm phạm miếu của ngươi.",
    },
    "Divine Majesty": {
        "name": "Thần Uy",
        "summary": "Nhận +5 điểm né tránh cộng thêm +1 điểm mỗi 1.000 danh vọng (tối đa +10 điểm).",
    },
    "Kneel": {
        "name": "Quỳ",
        "summary": "Địch kém ngươi hai cảnh giới bị làm chậm chiêu thức đầu tiên 2 giây.",
    },
    "Terrible Face": {
        "name": "Mặt Thần Dữ",
        "summary": "Tầng cường hóa Phong và Lôi của địch tích tụ chậm hơn 25%.",
    },
    "Answer Prayers": {
        "name": "Hiển Linh",
        "summary": "Đáp lời cầu nguyện của phàm nhân để nhận Hương Hỏa và danh vọng; phớt lờ sẽ mất Hương Hỏa.",
    },
    "Small Miracle": {
        "name": "Phép Nhỏ",
        "summary": "Mỗi mùa một lần chữa bệnh cho một NPC phàm nhân để nhận +20 Hương Hỏa.",
    },
    "Divine Light": {
        "name": "Thần Quang",
        "summary": "Đòn Quang của ngươi gây +10% sát thương trên thánh địa.",
    },
    "Worshipped, Therefore Mighty": {
        "name": "Hương Hỏa Thần Lực",
        "summary": "Giới hạn Thắp Hương tăng lên L5 +60 và còn ban +1% sinh lực tối đa mỗi 10 Hương Hỏa. Đánh đổi: Nếu không tiêu Hương Hỏa, đòn đánh của ngươi yếu đi 25% (L2 -25).",
    },
    "A God of This Land": {
        "name": "Thổ Thần",
        "summary": "Thánh Địa mở rộng sang cả các vùng lân cận. Đánh đổi: Ngoài các vùng có miếu của ngươi, hộ thuẫn yếu đi 20%.",
    },
    "The Faith Never Fades": {
        "name": "Tín Bất Diệt",
        "summary": "Hương Hỏa không bao giờ suy giảm và miếu sản sinh thêm 50%. Đánh đổi: Ngươi không thể rời khỏi các vùng có miếu của mình quá một năm mỗi lần.",
    },

    # --- 13. Vô Cực Đạo (vo_cuc) ---
    "Formless": {
        "name": "Vô Tướng",
        "summary": "Cấm Ngôn theo nhãn và Phá Giáp theo hệ không thể áp lên ngươi, còn Lộ Điểm Yếu lên ngươi giảm một nửa.",
    },
    "No Target": {
        "name": "Vô Đích",
        "summary": "Chiêu thức đầu tiên mỗi trận của địch chắc chắn bị né tránh.",
    },
    "Empty Shape": {
        "name": "Hình Trống",
        "summary": "Lộ Điểm Yếu và Phá Giáp lên ngươi ngắn hơn 1 nhịp.",
    },
    "Unbounded": {
        "name": "Vô Hạn",
        "summary": "Nhận 1 tầng Vô Biên mỗi giây trong trận (không giới hạn): L5 +1 mỗi tầng.",
    },
    "Early Seed": {
        "name": "Hạt Sớm",
        "summary": "Bắt đầu mỗi trận với 8 tầng Vô Biên.",
    },
    "Past the Limit": {
        "name": "Vượt Hạn",
        "summary": "Khi L5 chạm trần, các tầng Vô Biên tiếp theo cộng thêm +0.5% sát thương bạo kích mỗi tầng.",
    },
    "Return to One": {
        "name": "Vạn Pháp Quy Nhất",
        "summary": "Nhận L5 bằng 25% tầng cao nhất giữa L2 và L4 (tối đa +25) khi đang mất cân bằng.",
    },
    "Single Breath": {
        "name": "Nhất Tức",
        "summary": "Khi mọi chiêu thức đang gắn đều chung một hệ, chiêu thức tiêu hao ít hơn 15%.",
    },
    "One Path": {
        "name": "Nhất Lộ",
        "summary": "Khi chỉ giữ duy nhất Đạo này, tăng +10% cho mọi dòng chỉ số trong đó.",
    },
    "Emptiness Is Form": {
        "name": "Không Tức Thị Sắc",
        "summary": "Đòn đánh nhận L5 +1 mỗi 2% linh lực tối đa đã mất (tối đa +30).",
    },
    "Empty Vessel": {
        "name": "Bình Trống",
        "summary": "Khi dưới 20% linh lực, tiêu hao chiêu thức giảm một nửa.",
    },
    "Void Ward": {
        "name": "Hộ Hư",
        "summary": "Khiên hộ thuẫn của ngươi mạnh hơn 20% khi dưới 30% linh lực.",
    },
    "The First Breath": {
        "name": "Sơ Tức",
        "summary": "Lần thi triển đầu tiên của mỗi chiêu thức trong trận gây L5 +40.",
    },
    "Beginning": {
        "name": "Khởi Đầu",
        "summary": "Chiêu thức đầu tiên mỗi trận của ngươi kích hoạt ở giây thứ 1.",
    },
    "Before Taiji": {
        "name": "Tiền Thái Cực",
        "summary": "Đòn chiêu thức đầu tiên mỗi trận của ngươi nhận 50% xuyên khiên hộ thuẫn.",
    },
    "Beyond Limit": {
        "name": "Vô Cực",
        "summary": "Vô Hạn ban 2 tầng Vô Biên mỗi giây sau giây 20. Đánh đổi: Đòn đánh của ngươi gây ít hơn 30% sát thương trong 15 giây đầu (L2 -30).",
    },
    "Limitless Births Taiji": {
        "name": "Vô Cực Sinh Thái Cực",
        "summary": "Nâng tầng thấp nhất giữa L2 và L4 lên bằng điểm của tầng cao thứ hai. Đánh đổi: Phần thưởng L1 (tăng thêm) của ngươi chỉ tính một nửa.",
    },
    "The Great Void": {
        "name": "Đại Hư",
        "summary": "Không Tức Thị Sắc ban L5 +1 mỗi 1% linh lực đã mất (tối đa +70). Đánh đổi: Hồi phục linh lực của ngươi bằng 0.",
    },
    "The Formless Form": {
        "name": "Vô Tướng Chi Tướng",
        "summary": "Ngươi miễn nhiễm mọi lời nguyền trong 10 giây đầu mỗi trận. Đánh đổi: Các biến đổi theo nhãn của bản thân chỉ tính một nửa.",
    },

    # --- 14. Vũ Đạo (vu_dance) ---
    "On the Beat": {
        "name": "Hợp Tiết",
        "summary": "Đòn chiêu thức trúng đúng nhịp phách gây L5 +60.",
    },
    "Keep Time": {
        "name": "Giữ Nhịp",
        "summary": "Thời gian hồi chiêu thức nằm trong 5% quanh bội số nhịp sẽ khớp vào đúng nhịp.",
    },
    "Syncopation": {
        "name": "Nghịch Phách",
        "summary": "Đòn đánh lệch nhịp gây 1 tầng suy yếu hệ Phong trong 4 nhịp.",
    },
    "Spin": {
        "name": "Toàn",
        "summary": "Xen kẽ thức hoặc hệ của chiêu thức ban 1 tầng Xoay (tối đa 10, giảm 1/giây): L5 +3 mỗi tầng Xoay.",
    },
    "Turn Away": {
        "name": "Xoay Né",
        "summary": "Mỗi tầng Xoay ban +0.5 điểm né tránh.",
    },
    "Seven Colours": {
        "name": "Thất Sắc",
        "summary": "Khi gắn từ 4 chiêu thức nguyên tố trở lên, các tầng nguyên tố của ngươi kéo dài thêm 1 nhịp.",
    },
    "Grace": {
        "name": "Uyển Chuyển",
        "summary": "Mỗi chiêu thức thi triển ban +1 điểm né tránh trong 3 giây (tối đa +10); khi né tránh sẽ hoàn lại 10% tiêu hao của chiêu thức gần nhất.",
    },
    "Bow and Turn": {
        "name": "Cúi Xoay",
        "summary": "Né tránh đòn bạo kích đầu tiên nhắm vào ngươi mỗi trận.",
    },
    "Trailing Silk": {
        "name": "Lụa Bay",
        "summary": "Khi đã né tránh trong vòng 2 giây qua, hồi phục nhanh hơn 50%.",
    },
    "Sword Dance": {
        "name": "Kiếm Vũ",
        "summary": "Khi né tránh, đẩy nhanh đồng hồ chiêu kiếm kế tiếp thêm 0.5 giây và cường hóa nó với L5 +15.",
    },
    "Flourish": {
        "name": "Múa Hoa",
        "summary": "Đòn bạo kích kiếm của ngươi ban 2 tầng Xoay.",
    },
    "Ribbon Edge": {
        "name": "Lưỡi Lụa",
        "summary": "Đòn kiếm của ngươi gây 1 tầng suy yếu hệ Phong trong 4 nhịp.",
    },
    "Never the Same Dance": {
        "name": "Bất Trùng",
        "summary": "Chiêu thức nhận L5 +5 mỗi chiêu thức khác nhau đã thi triển trong 8 giây qua (tối đa +30).",
    },
    "Encore": {
        "name": "Tái Diễn",
        "summary": "Mỗi trận một lần sau khi mọi chiêu thức đang gắn đều đã thi triển, chiêu thức kế tiếp không tốn tài nguyên.",
    },
    "Variation": {
        "name": "Biến Khúc",
        "summary": "Thi triển cùng một chiêu thức hai lần liên tiếp tốn thêm 25% chi phí, khuyến khích biến hóa.",
    },
    "The Fight Is a Dance": {
        "name": "Chiến Như Vũ",
        "summary": "Hợp Tiết kích hoạt với mọi đòn chiêu thức trong vòng 50 ms quanh một nhịp. Đánh đổi: Đòn chiêu thức lệch nhịp gây ít hơn 20% sát thương (L2 -20).",
    },
    "Rainbow Robe": {
        "name": "Nghê Thường",
        "summary": "Giới hạn Xoay tăng lên 20 và không suy giảm khi ngươi tiếp tục xen kẽ. Đánh đổi: Không thể cùng gắn hai chiêu thức giống nhau cả thức lẫn hệ.",
    },
    "Feather Dance": {
        "name": "Vũ Lông",
        "summary": "Phần thưởng né tránh của Uyển Chuyển có thể vượt trần né tránh thêm +5 điểm. Đánh đổi: Sinh lực tối đa của ngươi thấp hơn 25%.",
    },

    # --- 15. Xạ Đạo (xa) ---
    "Full Draw": {
        "name": "Mãn Cung",
        "summary": "Chiêu cung chậm được giữ sẵn bằng điều kiện nhận L5 +5 mỗi giây giữ (tối đa +40) cho lần bắn kế tiếp.",
    },
    "Patient Aim": {
        "name": "Ngắm Lâu",
        "summary": "Các chiêu cung chậm của ngươi không thể bị né tránh.",
    },
    "Loosed": {
        "name": "Buông Dây",
        "summary": "Sau khi bắn một chiêu cung chậm, đòn đánh thường gây L5 +20 trong 3 giây.",
    },
    "Rain of Arrows": {
        "name": "Tiễn Vũ",
        "summary": "Chiêu cung nhanh tách thành 3 mũi tên ở mức 40% mỗi mũi (tổng 120%), mỗi mũi tính là một đòn riêng.",
    },
    "Scatter": {
        "name": "Tản",
        "summary": "Mỗi mũi tên trúng đích gây 1 tầng suy yếu hệ Phong trong 3 nhịp.",
    },
    "Quick Hands": {
        "name": "Tay Nhanh",
        "summary": "Đòn đánh thường bằng cung của ngươi bắn hai lần ở mức 55% mỗi lần.",
    },
    "Never a Miss": {
        "name": "Bách Phát Bách Trúng",
        "summary": "Độ chính xác dư trên né tránh của địch chuyển đổi theo tỉ lệ 2:1 thành tỉ lệ bạo kích trong giới hạn bạo kích.",
    },
    "Called Shot": {
        "name": "Chỉ Điểm",
        "summary": "Đòn bạo kích cung đầu tiên mỗi trận của ngươi gây Lộ Điểm Yếu trong 1 nhịp.",
    },
    "Eye on the Heart": {
        "name": "Nhắm Tim",
        "summary": "Đòn bạo kích cung lên địch trên 80% sinh lực gây L5 +15.",
    },
    "Spirit Arrows": {
        "name": "Linh Tiễn",
        "summary": "Trả chi phí chiêu cung bằng thần thức thay cho linh lực, giải phóng bể linh lực cho hộ thuẫn.",
    },
    "Thought Arrow": {
        "name": "Niệm Tiễn",
        "summary": "Đòn cung gây L5 +1 mỗi 4% thần thức vượt trội so với địch (tối đa +15).",
    },
    "Unseen Shaft": {
        "name": "Tên Vô Hình",
        "summary": "Đòn cung của ngươi không thể bị đỡ.",
    },
    "The Hunt": {
        "name": "Đi Săn",
        "summary": "Linh thú bị hạ rơi thêm +1 lượt nguyên liệu và các cuộc đi săn chủ động được tính là trận dự liệu trước.",
    },
    "Wounded Prey": {
        "name": "Thú Bị Thương",
        "summary": "Gây L5 +15 lên linh thú dưới 50% sinh lực.",
    },
    "Track the Fleeing": {
        "name": "Đuổi Theo",
        "summary": "Địch mang từ 5 tầng suy yếu hệ Phong trở lên không thể trốn thoát khỏi ngươi.",
    },
    "Shooting the Suns": {
        "name": "Xạ Nhật",
        "summary": "Giới hạn của Mãn Cung tăng lên L5 +70. Đánh đổi: Không thể gắn chiêu thức nhanh và các chiêu cung tốn thêm 25% chi phí.",
    },
    "Ten Thousand Arrows": {
        "name": "Vạn Tiễn",
        "summary": "Tiễn Vũ bắn 5 mũi tên ở mức 26% mỗi mũi. Đánh đổi: Đòn bạo kích cung của ngươi gây ít hơn 30% sát thương bạo kích cộng thêm.",
    },
    "The Hawk Never Misses": {
        "name": "Ưng Bất Thất",
        "summary": "Đòn đánh của ngươi không thể bị né tránh. Đánh đổi: Bách Phát Bách Trúng không ban bạo kích và sát thương bạo kích của ngươi giảm 20%.",
    },
    "Mind Bow": {
        "name": "Tâm Cung",
        "summary": "Linh Tiễn áp dụng cho mọi chiêu thức ngươi gắn. Đánh đổi: Pháp bảo của ngươi tiêu tốn thêm 50% thần thức.",
    },
}

L10N_EN_EFFECTS: dict[str, dict[str, str]] = {
    # --- 1. Cốt Đạo (cot) ---
    "Bone Plates": {
        "name": "Bone Plates",
        "summary": "Your body shield splits into 5 regrowing Plates; each hit breaks at most one Plate, regrowing every 4 s.",
    },
    "Calcify": {
        "name": "Calcify",
        "summary": "Your Chaos resistance is +10 per unbroken Plate.",
    },
    "Splintered Plate": {
        "name": "Splintered Plate",
        "summary": "When a Plate breaks, deal 1% of your max health as Physical to the attacker.",
    },
    "Draw the Bone": {
        "name": "Draw the Bone",
        "summary": "Each Physical art spends 2% of your max health for the fight to deal L5 +25.",
    },
    "Bone Shard": {
        "name": "Bone Shard",
        "summary": "Your Physical crits apply 1 Bleed stack.",
    },
    "Hollow Bones": {
        "name": "Hollow Bones",
        "summary": "Each 10% max health spent on Draw the Bone grants +2% art speed.",
    },
    "Marrow Spring": {
        "name": "Marrow Spring",
        "summary": "Each broken Plate that regrows heals you for 2% of max health.",
    },
    "Knit": {
        "name": "Knit",
        "summary": "Your body shield regains 1% of max health each pulse while you are not hit.",
    },
    "Bone Deep": {
        "name": "Bone Deep",
        "summary": "Bleed ticks on you are 50% weaker.",
    },
    "Bone Wall": {
        "name": "Bone Wall",
        "summary": "Your bone companion soaks 20% of each incoming hit, trading power share (floor 50%).",
    },
    "Reassemble": {
        "name": "Reassemble",
        "summary": "Your companion's power share recovers 1% per second.",
    },
    "Bone Toss": {
        "name": "Bone Toss",
        "summary": "Your companion's hits apply 1 Metal debuff stack for 4 pulses.",
    },
    "Skull Ward": {
        "name": "Skull Ward",
        "summary": "Your body shield also stops Soul hits at 30% of its value, while Plates regrow 1 s slower.",
    },
    "Hard Head": {
        "name": "Hard Head",
        "summary": "Slackened Soul on you is halved.",
    },
    "Grinning Skull": {
        "name": "Grinning Skull",
        "summary": "When a Soul hit breaks your body shield, apply Slackened Soul to the attacker.",
    },
    "Strength from the Inside Out": {
        "name": "Strength from the Inside Out",
        "summary": "Bone Plates regrow after 2 s instead of 4 s. Closes: Your ward strength is halved.",
    },
    "White Bone Demon": {
        "name": "White Bone Demon",
        "summary": "Draw the Bone spends 4% max health per art and grants L5 +40. Closes: Your health regeneration is 0.",
    },
    "Bones of the Ancients": {
        "name": "Bones of the Ancients",
        "summary": "Plates regrow 1 s sooner per 20 root bone above 30 (floor 2 s). Closes: Your art speed is -25%.",
    },
    "Bone Legion": {
        "name": "Bone Legion",
        "summary": "Bone Wall soaks 35% of incoming hits and its power floor rises to 70%. Closes: You cannot slot a ward in an art slot.",
    },

    # --- 2. Đại Đạo (dai) ---
    "The Great Way Is Simple": {
        "name": "The Great Way Is Simple",
        "summary": "Each empty art slot grants L5 +10 (cap +40) and -5% art cost.",
    },
    "Quiet Room": {
        "name": "Quiet Room",
        "summary": "With 2+ empty art slots, gain +10% linh lực regeneration.",
    },
    "Nothing Extra": {
        "name": "Nothing Extra",
        "summary": "Your arts with no rider deal L5 +8.",
    },
    "One Art, One Ward": {
        "name": "One Art, One Ward",
        "summary": "While slotting exactly one damaging art and one ward, the art deals L5 +35 and the ward is 35% stronger.",
    },
    "Single Focus": {
        "name": "Single Focus",
        "summary": "Your one art's cooldown is 10% shorter.",
    },
    "Single Guard": {
        "name": "Single Guard",
        "summary": "Your one ward costs 20% less.",
    },
    "Letting Go": {
        "name": "Letting Go",
        "summary": "Gain +4% to this Dao's stat lines per unglimpsed Dao slot and +3% max health per empty artifact slot.",
    },
    "Few Things": {
        "name": "Few Things",
        "summary": "With 2 or fewer artifacts equipped, your arts cost 10% less.",
    },
    "One Technique": {
        "name": "One Technique",
        "summary": "With no auxiliary technique, gain +8% to your main technique's bonuses.",
    },
    "Return to the True": {
        "name": "Return to the True",
        "summary": "Your hits ignore Earth's Physical dampen and the foe's damage-taken dampen.",
    },
    "Plain Hit": {
        "name": "Plain Hit",
        "summary": "Your basic attack ignores 15 resistance points.",
    },
    "No Tricks": {
        "name": "No Tricks",
        "summary": "Decoys and false images do not absorb your hits.",
    },
    "No Forms Beat All Forms": {
        "name": "No Forms Beat All Forms",
        "summary": "With no damaging art slotted, your basic attack deals L5 +50 and has 20% shorter cooldown.",
    },
    "Ordinary Hand": {
        "name": "Ordinary Hand",
        "summary": "Your basic attack gains +5 pp crit chance.",
    },
    "Flowing Form": {
        "name": "Flowing Form",
        "summary": "Each basic hit grants +1% basic attack damage for the fight (cap +30%).",
    },
    "Less Is Everything": {
        "name": "Less Is Everything",
        "summary": "The Great Way Is Simple grants L5 +15 per empty slot (cap +60). Closes: You may slot at most 2 arts.",
    },
    "The One": {
        "name": "The One",
        "summary": "One Art, One Ward rises to L5 +60 and +60% ward strength. Closes: You may slot only one art and one ward, nothing else (no talismans, no escape).",
    },
    "No Forms": {
        "name": "No Forms",
        "summary": "Your basic attack counts as every form tag for modifiers. Closes: You cannot slot damaging arts or talismans, and your basic cooldown is 20% longer.",
    },
    "Return to Simplicity": {
        "name": "Return to Simplicity",
        "summary": "Letting Go's bonuses double. Closes: You can hold at most 2 Daos.",
    },

    # --- 3. Diệt Đạo (diet) ---
    "Ruin": {
        "name": "Ruin",
        "summary": "Your hits deal L5 +8 per distinct damage type dealt to the target this fight (cap +32).",
    },
    "Crack": {
        "name": "Crack",
        "summary": "Your crits apply Sundered.",
    },
    "Broken Things": {
        "name": "Broken Things",
        "summary": "Your hits deal L5 +12 against targets with all ward shields broken.",
    },
    "Shatter Every Guard": {
        "name": "Shatter Every Guard",
        "summary": "Sundered you apply can hold one batch per damage type simultaneously.",
    },
    "Weak Point": {
        "name": "Weak Point",
        "summary": "Your first hit each fight applies Sundered for its largest damage type.",
    },
    "Brittle Body": {
        "name": "Brittle Body",
        "summary": "A Sundered target's block is halved against your hits.",
    },
    "Annihilate": {
        "name": "Annihilate",
        "summary": "Your Chaos hits gain L5 +1 per 2% of your max health missing (cap +40).",
    },
    "Unravel": {
        "name": "Unravel",
        "summary": "Your Chaos hits strip 1 buff stack from the foe (once per pulse).",
    },
    "Extinction Touch": {
        "name": "Extinction Touch",
        "summary": "Your basic attack converts 30% of its damage to Chaos.",
    },
    "Collapse": {
        "name": "Collapse",
        "summary": "Breaking 2 ward shields in one hit gives your next hit L5 +30 and raises the foe's next ward cost by 50%.",
    },
    "Momentum of Ruin": {
        "name": "Momentum of Ruin",
        "summary": "When your hit breaks a shield, your next hit deals L5 +15.",
    },
    "Aftermath": {
        "name": "Aftermath",
        "summary": "Carry killing-blow overkill into your next fight this season as up to L5 +20 on your first hit.",
    },
    "Calamity Fuel": {
        "name": "Calamity Fuel",
        "summary": "Health paid for arts adds L5 +2 per 1% of max health paid (cap +40) to your next hit.",
    },
    "Nothing Spared": {
        "name": "Nothing Spared",
        "summary": "While below 50% health, your crits apply Sundered.",
    },
    "Ruined Vessel": {
        "name": "Ruined Vessel",
        "summary": "While below 50% health, your hits ignore 15 resistance points.",
    },
    "Nothing Is Left Standing": {
        "name": "Nothing Is Left Standing",
        "summary": "Your hits ignore 30% of the target's resistance. Closes: You take 30% more damage of every type.",
    },
    "Silent Extinction": {
        "name": "Silent Extinction",
        "summary": "Your Chaos hits gain 50% ward-shield bypass. Closes: You cannot regenerate linh lực.",
    },
    "The World Ends": {
        "name": "The World Ends",
        "summary": "Calamity Fuel's cap rises to the L5 ceiling (+100). Closes: Your max health is 40% lower.",
    },
    "Ruin Upon Ruin": {
        "name": "Ruin Upon Ruin",
        "summary": "Ruin counts every damage type twice (cap +72). Closes: You must deal at least 3 damage types or your hits deal 30% less (L2 -30).",
    },

    # --- 4. Hóa Đạo (hoa_change) ---
    "Beast Form": {
        "name": "Beast Form",
        "summary": "In Beast Form, basic attack cooldown -30%, +40% damage and beast tag; cannot fire seal or formation arts.",
    },
    "Feral": {
        "name": "Feral",
        "summary": "In Beast Form, gain +5% health leech on basic attacks.",
    },
    "Pounce": {
        "name": "Pounce",
        "summary": "Entering Beast Form makes your next basic attack crit.",
    },
    "Giant Form": {
        "name": "Giant Form",
        "summary": "In Giant Form, gain +40% max health, +40 block, and +15% hit damage; art speed -30% and evade 0.",
    },
    "Grow": {
        "name": "Grow",
        "summary": "The first time you enter Giant Form each fight, heal the health gained.",
    },
    "Stomp": {
        "name": "Stomp",
        "summary": "Entering Giant Form delays the foe's next art by 0.5 s.",
    },
    "Small Form": {
        "name": "Small Form",
        "summary": "In Small Form, gain +20 pp evade while max health is -30% and hit damage is -20%.",
    },
    "Slip Through": {
        "name": "Slip Through",
        "summary": "Entering Small Form cleanses 1 curse.",
    },
    "Tiny Bite": {
        "name": "Tiny Bite",
        "summary": "In Small Form, your crits apply 1 Bleed stack.",
    },
    "Elemental Form": {
        "name": "Elemental Form",
        "summary": "Convert 50% of hit damage to your highest element, gain +60 resistance to it, and double its buff stacks.",
    },
    "Element Skin": {
        "name": "Element Skin",
        "summary": "Entering Elemental Form grants 10 buff stacks of its element.",
    },
    "Shifting Element": {
        "name": "Shifting Element",
        "summary": "You may choose your second-highest purity element for Elemental Form.",
    },
    "Ten Thousand Changes": {
        "name": "Ten Thousand Changes",
        "summary": "Set up to 3 Forms with guards; switch once per 4 s, cleansing 3 debuff stacks and gaining L5 +15 for 1 s.",
    },
    "Smooth Change": {
        "name": "Smooth Change",
        "summary": "Your first Form switch each fight ignores the 4 s lockout.",
    },
    "Memory of Form": {
        "name": "Memory of Form",
        "summary": "Each distinct Form used this fight grants +3% damage.",
    },
    "Any Shape, Any Answer": {
        "name": "Any Shape, Any Answer",
        "summary": "Ten Thousand Changes holds 5 Forms and switches every 2 s. Closes: Your max health is 20% lower in every Form.",
    },
    "True Giant": {
        "name": "True Giant",
        "summary": "Giant Form grants +80% max health and reduces its art speed penalty to -15%. Closes: You are always locked in Giant Form.",
    },
    "Become the Element": {
        "name": "Become the Element",
        "summary": "Elemental Form converts 100% and grants +100 resistance. Closes: Damage of the element that overcomes yours deals you 50% more.",
    },

    # --- 5. Huyễn Đạo (huyen) ---
    "Mirage": {
        "name": "Mirage",
        "summary": "Gain +1 pp evade per 5% thần thức above the foe's (cap +15 pp), unaffected by foe accuracy.",
    },
    "Blurred Shape": {
        "name": "Blurred Shape",
        "summary": "Gain +4 pp evade for the first 10 s of each fight.",
    },
    "Mirage Strike": {
        "name": "Mirage Strike",
        "summary": "After you evade, your next Soul hit gains +5% x_soul.",
    },
    "The Mirror Returns": {
        "name": "The Mirror Returns",
        "summary": "Reflect 20% of each art hit fully stopped by your wards back to the attacker.",
    },
    "Mirror Ward": {
        "name": "Mirror Ward",
        "summary": "Your first ward each fight is 20% stronger.",
    },
    "Cracked Mirror": {
        "name": "Cracked Mirror",
        "summary": "When your ward shield breaks, reflect 50% of the breaking hit.",
    },
    "Sow Demons": {
        "name": "Sow Demons",
        "summary": "Your Soul hits add 2 fight heart demon to the foe; every 10 applies Slowed Time and grants +2% x_soul.",
    },
    "Shared Nightmare": {
        "name": "Shared Nightmare",
        "summary": "Fear and soul curses you apply last 1 pulse longer.",
    },
    "Reflected Demon": {
        "name": "Reflected Demon",
        "summary": "Heart-demon and curse effects the foe uses against you are reflected.",
    },
    "Dust in the Eyes": {
        "name": "Dust in the Eyes",
        "summary": "Your hits apply 2 Earth debuff stacks for 4 pulses and your Earth debuff stacks count 50% stronger.",
    },
    "Dusty Veil": {
        "name": "Dusty Veil",
        "summary": "Gain +5 pp evade while the foe bears 10+ Earth debuff stacks.",
    },
    "Dust Settles": {
        "name": "Dust Settles",
        "summary": "Earth debuff batches applied to a foe with 10+ stacks last 1 pulse longer.",
    },
    "Moon in Water": {
        "name": "Moon in Water",
        "summary": "Hold up to 2 Decoys that absorb art hits dealing >= 15% max health; rebuild 1 every 15 s.",
    },
    "Ripple Step": {
        "name": "Ripple Step",
        "summary": "When a Decoy breaks, gain +10 pp evade for 1 pulse.",
    },
    "More Moons": {
        "name": "More Moons",
        "summary": "Decoys rebuild every 6 s while your thần thức exceeds the foe's.",
    },
    "The Enemy Fights a Dream": {
        "name": "The Enemy Fights a Dream",
        "summary": "Decoys cap at 3 and rebuild every 12 s. Closes: Your max health is 25% lower.",
    },
    "Flowers in a Mirror": {
        "name": "Flowers in a Mirror",
        "summary": "The Mirror Returns reflects 40% and also reflects basic attacks. Closes: Your own arts deal 25% less (L2 -25).",
    },
    "A World of Dust": {
        "name": "A World of Dust",
        "summary": "Your Earth debuff stacks also lower the foe's crit chance by 0.3 pp each. Closes: You cannot crit.",
    },

    # --- 6. Long Đạo (long) ---
    "Dragon Blood": {
        "name": "Dragon Blood",
        "summary": "Your hits gain flat damage equal to 0.6% of your max health.",
    },
    "Dragon's Girth": {
        "name": "Dragon's Girth",
        "summary": "Gain +2 block per 10% max health above your realm base.",
    },
    "Dragon's Vigour": {
        "name": "Dragon's Vigour",
        "summary": "Gain +1% health regeneration per 10% max health above your realm base.",
    },
    "Dragon Scales": {
        "name": "Dragon Scales",
        "summary": "Split your body shield into two full-value Scales (Physical/Force and Elemental); one hit breaks at most one.",
    },
    "Polished Scale": {
        "name": "Polished Scale",
        "summary": "An unbroken Scale stops 10% more damage.",
    },
    "The Reverse Scale": {
        "name": "The Reverse Scale",
        "summary": "When a crit hits you, your next hit deals L5 +30.",
    },
    "Dragon's Roar": {
        "name": "Dragon's Roar",
        "summary": "At 2 s and every 20 s after, roar to Silence the foe's most-slotted tag for 1 pulse and weaken it for 2 pulses.",
    },
    "Opening Roar": {
        "name": "Opening Roar",
        "summary": "Your first Dragon's Roar fires at 1 s.",
    },
    "Roar of Kings": {
        "name": "Roar of Kings",
        "summary": "Lower-realm foes have their next art delayed 1 s after a roar.",
    },
    "The Hoard": {
        "name": "The Hoard",
        "summary": "Gain +1% artifact power per 10% of realm stone wealth carried (cap +25%).",
    },
    "Hoarder": {
        "name": "Hoarder",
        "summary": "Spirit stones you carry cannot be stolen.",
    },
    "Dragon's Greed": {
        "name": "Dragon's Greed",
        "summary": "Deal +10% damage against wealthier foes.",
    },
    "Call the Rain": {
        "name": "Call the Rain",
        "summary": "Cold hits grant Water buff stacks and Lightning hits apply Thunder debuffs; at 15+ Water, Lightning gains L5 +15.",
    },
    "Rain Cloud": {
        "name": "Rain Cloud",
        "summary": "Start each fight with 10 Water buff stacks.",
    },
    "Wet Target": {
        "name": "Wet Target",
        "summary": "Foes bearing Ice stacks take +10% damage from your Lightning.",
    },
    "The Dragon Wakes": {
        "name": "The Dragon Wakes",
        "summary": "Dragon Blood scales at 1.2% of max health instead of 0.6%. Closes: Your art speed is -20%.",
    },
    "Ninefold Scales": {
        "name": "Ninefold Scales",
        "summary": "Gain two more Scales covering Chaos (50%) and Soul (30%). Closes: Your ward strength is halved.",
    },
    "Lord of the Four Seas": {
        "name": "Lord of the Four Seas",
        "summary": "Call the Rain grants L5 +35 and triggers from 10 Water stacks. Closes: You cannot apply Burn.",
    },

    # --- 7. Luân Hồi Đạo (luan_hoi) ---
    "The Wheel Turns": {
        "name": "The Wheel Turns",
        "summary": "Every 6 s cycle through Six Paths (Heaven L5 +20, Asura +10 pp crit, Human +20% speed, Beast +40 block, Hungry Ghost +3% leech, Hell +40 resist).",
    },
    "Wheel Spins Faster": {
        "name": "Wheel Spins Faster",
        "summary": "The Wheel advances every 5 s instead of 6 s.",
    },
    "Hold the Path": {
        "name": "Hold the Path",
        "summary": "Once per fight on crit, hold the current Path for one extra turn.",
    },
    "Memory of Lives": {
        "name": "Memory of Lives",
        "summary": "At a Dao glimpse, you may be offered one Dao your previous life held as a fourth choice.",
    },
    "Familiar Art": {
        "name": "Familiar Art",
        "summary": "Techniques of a kind you mastered before learn 20% faster.",
    },
    "Old Enemy": {
        "name": "Old Enemy",
        "summary": "Deal L5 +15 against a cultivator who defeated you before.",
    },
    "Rebirth": {
        "name": "Rebirth",
        "summary": "Once per fight refuse Down, swap to your second loadout, and heal 50% of max health.",
    },
    "Shed the Old": {
        "name": "Shed the Old",
        "summary": "When reborn, cleanse every debuff and curse on you.",
    },
    "Infant Strength": {
        "name": "Infant Strength",
        "summary": "For 5 s after Rebirth, your hits deal L5 +30.",
    },
    "Send On": {
        "name": "Send On",
        "summary": "Your Soul hits gain +1% x_soul per 2 pp of foe health below 50% (cap +25%).",
    },
    "Calm Passage": {
        "name": "Calm Passage",
        "summary": "Your Soul lockout is 0.2 s shorter.",
    },
    "Released": {
        "name": "Released",
        "summary": "Ghost and undead foes take 20% more damage from you.",
    },
    "Walk All Six": {
        "name": "Walk All Six",
        "summary": "Each Path visited this fight leaves 30% of its bonus behind for the rest of the fight.",
    },
    "Asura's Path": {
        "name": "Asura's Path",
        "summary": "While on the Asura Path, your crits apply 2 Bleed stacks.",
    },
    "Hell's Path": {
        "name": "Hell's Path",
        "summary": "While on the Hell Path, curses on you last 1 pulse less.",
    },
    "Death Is a Door": {
        "name": "Death Is a Door",
        "summary": "Rebirth may refuse Down twice, returning to your first loadout on the second. Closes: Your max health is 30% lower.",
    },
    "Turn the Wheel by Hand": {
        "name": "Turn the Wheel by Hand",
        "summary": "Choose the Wheel's Path order before the fight and skip one Path. Closes: The Wheel is locked to turning every 8 s.",
    },
    "Six Paths as One": {
        "name": "Six Paths as One",
        "summary": "Walk All Six keeps 50% residue instead of 30%. Closes: The Wheel turns every 9 s.",
    },
    "Eternal Return": {
        "name": "Eternal Return",
        "summary": "Expired element buff batches return once at half size as the next generating element. Closes: Your element batches last 30% shorter.",
    },

    # --- 8. Ma Đạo (ma) ---
    "Demon Power": {
        "name": "Demon Power",
        "summary": "Pay art costs with heart demon instead of linh lực (1 heart demon per 1% max linh lực cost).",
    },
    "Feed the Demon": {
        "name": "Feed the Demon",
        "summary": "Each fight you win adds 5 heart demon.",
    },
    "Demon's Breath": {
        "name": "Demon's Breath",
        "summary": "While paying in heart demon, your Chaos hits deal L5 +12.",
    },
    "Blood Sacrifice": {
        "name": "Blood Sacrifice",
        "summary": "Before a foreseen fight, sacrifice 20% health, 3 months lifespan, or a creature for fight-long L5 +25.",
    },
    "Small Rite": {
        "name": "Small Rite",
        "summary": "A 10% starting health sacrifice grants L5 +12.",
    },
    "Blood Returns": {
        "name": "Blood Returns",
        "summary": "Winning a fight after a sacrifice restores 20% health afterward.",
    },
    "Corruption": {
        "name": "Corruption",
        "summary": "Your hits convert 30% to Chaos and your Chaos crits apply Sundered and Withering.",
    },
    "Dark Drink": {
        "name": "Dark Drink",
        "summary": "Your Chaos hits leech 2% of damage dealt as health.",
    },
    "Spread the Rot": {
        "name": "Spread the Rot",
        "summary": "Chaos hits on a Sundered foe apply 2 Poison stacks for 4 pulses.",
    },
    "Forbidden Arts": {
        "name": "Forbidden Arts",
        "summary": "Forbidden-tagged arts cost 30% less in outside-fight prices and deal L5 +15.",
    },
    "Hidden Practice": {
        "name": "Hidden Practice",
        "summary": "Forbidden-art use is recorded only if the foe survives.",
    },
    "Damned Anyway": {
        "name": "Damned Anyway",
        "summary": "With 3+ forbidden arts slotted, gain +10% to all damage.",
    },
    "Demon Body": {
        "name": "Demon Body",
        "summary": "Your health regeneration drops to a quarter, but your leech is tripled and also reads ticks.",
    },
    "Demon Hide": {
        "name": "Demon Hide",
        "summary": "Chaos damage taken is reduced by 20%.",
    },
    "Monstrous": {
        "name": "Monstrous",
        "summary": "Take 15% less Chaos and Cold damage, but 20% more Light damage.",
    },
    "Embrace the Demon": {
        "name": "Embrace the Demon",
        "summary": "Demon Power costs half the heart demon and never causes qi deviation. Closes: Your heart demon never decays naturally and righteous sects will not trade with you.",
    },
    "Heavenly Demon": {
        "name": "Heavenly Demon",
        "summary": "Corruption converts 50% to Chaos and its crits also apply Slackened Soul. Closes: You take 30% more Light damage.",
    },
    "The Price Is Paid Later": {
        "name": "The Price Is Paid Later",
        "summary": "Blood Sacrifice may take two offerings before a fight. Closes: Every fight you sacrifice in costs 1 extra month of lifespan, win or lose.",
    },

    # --- 9. Ngũ Hành Đạo (ngu_hanh) ---
    "Mother Feeds Child": {
        "name": "Mother Feeds Child",
        "summary": "Firing an art after its generating element grants L5 +25 and 25% lower cost.",
    },
    "The Cycle Turns": {
        "name": "The Cycle Turns",
        "summary": "Each art fired grants 2 buff stacks of the next generating element for 6 pulses.",
    },
    "Child Returns": {
        "name": "Child Returns",
        "summary": "Firing three arts in generating order within 4 s restores 6% max linh lực.",
    },
    "Overcome": {
        "name": "Overcome",
        "summary": "Elemental hits strip 2 overcome buff stacks (1/pulse) and deal L5 +3 per stack removed in 3 s (cap +30).",
    },
    "Know the Enemy": {
        "name": "Know the Enemy",
        "summary": "At fight start, your overcoming-element art readies at half cooldown.",
    },
    "Turned Against": {
        "name": "Turned Against",
        "summary": "Damage from the element overcoming your highest root is dampened 10%.",
    },
    "Balance": {
        "name": "Balance",
        "summary": "Your hits gain L5 +8 per stack in your smallest of the five base-element buff piles (cap +40).",
    },
    "Even Breath": {
        "name": "Even Breath",
        "summary": "While holding buff stacks of all five base elements, regenerate both pools 25% faster.",
    },
    "Fill the Gap": {
        "name": "Fill the Gap",
        "summary": "Each pulse, gain 1 buff stack of your smallest base element.",
    },
    "Five Turning": {
        "name": "Five Turning",
        "summary": "One chosen art rotates element and damage type through the generating cycle on every firing.",
    },
    "Colour Change": {
        "name": "Colour Change",
        "summary": "Each element rotation grants 3 buff stacks of the new element.",
    },
    "Full Turn": {
        "name": "Full Turn",
        "summary": "Every 5th firing of a rotating art deals L5 +40.",
    },
    "Harmony": {
        "name": "Harmony",
        "summary": "Generating pairs of element buff stacks each count 25% stronger while both are held.",
    },
    "Two as One": {
        "name": "Two as One",
        "summary": "Dual-element arts grant buff stacks of both elements.",
    },
    "Harmonious Root": {
        "name": "Harmonious Root",
        "summary": "Your lowest-purity element counts +10 purity for stack effects.",
    },
    "All Five Turn as One": {
        "name": "All Five Turn as One",
        "summary": "Every art grants 1 buff stack of its child element and the next art always counts as its child. Closes: Your stacks of any single element cannot exceed 12.",
    },
    "The Wheel Without End": {
        "name": "The Wheel Without End",
        "summary": "Mother Feeds Child triggers if the generating element fired within 4 s regardless of arts between. Closes: Consecutive arts of the same element cost 50% more.",
    },
    "Overcoming Heaven": {
        "name": "Overcoming Heaven",
        "summary": "Overcome strips 5 stacks and grants you 5 buff stacks of your overcoming element. Closes: Your arts cannot apply debuff stacks.",
    },
    "Five Phases Body": {
        "name": "Five Phases Body",
        "summary": "Five Turning rotation applies to every art you slot. Closes: You may slot at most 3 arts.",
    },

    # --- 10. Nho Đạo (nho) ---
    "Vast Righteousness": {
        "name": "Vast Righteousness",
        "summary": "Righteousness (0-100) gained in just fights grants Light and Force hits L5 +1 per 4 points.",
    },
    "Just Cause": {
        "name": "Just Cause",
        "summary": "Deal +10% damage in fights where the foe struck first.",
    },
    "Shame the Wicked": {
        "name": "Shame the Wicked",
        "summary": "Demonic foes deal 10% less damage to you.",
    },
    "Written Art": {
        "name": "Written Art",
        "summary": "Inscribe one art before a foreseen fight for +10% damage per season inscribed (cap +30%).",
    },
    "Practised Character": {
        "name": "Practised Character",
        "summary": "Your inscribed art's first firing comes 1 s sooner.",
    },
    "Ink on the Blade": {
        "name": "Ink on the Blade",
        "summary": "Your inscribed art applies Exposed on its first hit.",
    },
    "The Rite of Combat": {
        "name": "The Rite of Combat",
        "summary": "In foreseen duels and challenges, gain +10% damage and +10% resistance for the fight.",
    },
    "Courtesy": {
        "name": "Courtesy",
        "summary": "Decline NPC challenge duels without losing renown.",
    },
    "Order in Chaos": {
        "name": "Order in Chaos",
        "summary": "In ambush fights, curses on you last 1 pulse less.",
    },
    "Learning Without End": {
        "name": "Learning Without End",
        "summary": "Gain +5% comprehension per other Dao held (cap +15%).",
    },
    "Diligent": {
        "name": "Diligent",
        "summary": "Seclusion cultivation progress +3%.",
    },
    "Read Widely": {
        "name": "Read Widely",
        "summary": "Learn techniques one tier above your sect rank via quest.",
    },
    "Command": {
        "name": "Command",
        "summary": "Every 12 s, speak a Command that delays the foe's next ready art by up to 2 s.",
    },
    "Halt": {
        "name": "Halt",
        "summary": "Your first Command fires at 3 s.",
    },
    "Silence the Unjust": {
        "name": "Silence the Unjust",
        "summary": "Your Silence lasts 1 pulse longer against demonic foes.",
    },
    "The Pen Cuts Deeper": {
        "name": "The Pen Cuts Deeper",
        "summary": "Written Art may inscribe 2 arts with a +50% cap. Closes: Your non-inscribed arts deal 20% less (L2 -20).",
    },
    "Boundless Righteousness": {
        "name": "Boundless Righteousness",
        "summary": "Vast Righteousness grants L5 +1 per 2 Righteousness points. Closes: Each unjust fight costs 20 Righteousness.",
    },
    "Words Bind Heaven": {
        "name": "Words Bind Heaven",
        "summary": "Command triggers every 8 s instead of 12 s. Closes: Your hits deal 25% less (L2 -25).",
    },

    # --- 11. Phân Thân Đạo (phan_than) ---
    "Split Self": {
        "name": "Split Self",
        "summary": "Summon a Clone companion that copies your first damaging art at 1.5x cooldown with no cost.",
    },
    "Quick Split": {
        "name": "Quick Split",
        "summary": "Your Clone's first firing arrives at half cooldown.",
    },
    "Clone Swap": {
        "name": "Clone Swap",
        "summary": "Once per fight, redirect an incoming hit onto your Clone.",
    },
    "Split the Blow": {
        "name": "Split the Blow",
        "summary": "While holding Mirror Images (start 3, regrow every 6 s), 25% of each incoming hit splits away harmlessly.",
    },
    "Image Start": {
        "name": "Image Start",
        "summary": "Start each fight with 1 extra Mirror Image.",
    },
    "Shattered Image": {
        "name": "Shattered Image",
        "summary": "When an Image is lost, gain +5 pp evade for 1 pulse.",
    },
    "Avatar": {
        "name": "Avatar",
        "summary": "An Avatar cultivates at home while you travel, granting 30% seclusion progress during travel seasons.",
    },
    "Avatar Watch": {
        "name": "Avatar Watch",
        "summary": "Your Avatar guards your cave abode against events.",
    },
    "Swap Home": {
        "name": "Swap Home",
        "summary": "Once a year, swap places with your Avatar to return home instantly.",
    },
    "Shared Mind": {
        "name": "Shared Mind",
        "summary": "If your first damaging art is a Soul art, your Clone's copy uses its own separate Soul lockout.",
    },
    "Shared Sight": {
        "name": "Shared Sight",
        "summary": "Every 4th Clone hit inflicts Slackened Soul.",
    },
    "Mind Link": {
        "name": "Mind Link",
        "summary": "Your Clone's power share rises by +3%.",
    },
    "Many Hands": {
        "name": "Many Hands",
        "summary": "Gain +1 art slot (rare one-off bonus slot).",
    },
    "Handy": {
        "name": "Handy",
        "summary": "Your slot-4+ arts cost 10% less.",
    },
    "All Hands": {
        "name": "All Hands",
        "summary": "When all art slots are filled, gain +5% art speed.",
    },
    "There Are Three of You": {
        "name": "There Are Three of You",
        "summary": "Maintain 2 Clones copying your first two damaging arts within the shared companion cap. Closes: You cannot attach any other companion, and your max health is 20% lower.",
    },
    "Hall of Mirrors": {
        "name": "Hall of Mirrors",
        "summary": "Split the Blow redirects 40% of each hit and Images regrow every 4 s. Closes: Your hits deal 20% less (L2 -20).",
    },
    "The Avatar Walks": {
        "name": "The Avatar Walks",
        "summary": "Your Avatar holds a fifth Dao glimpse of its own. Closes: Your Avatar's Dao counts at 50% for stat lines.",
    },

    # --- 12. Thần Đạo (than) ---
    "Burn Incense Before the Tablet": {
        "name": "Burn Incense Before the Tablet",
        "summary": "Before a foreseen fight, spend Incense for L5 +5 per 10 Incense (cap +40).",
    },
    "Small Offering": {
        "name": "Small Offering",
        "summary": "Start each fight with a body shield of 3% max health per shrine owned (cap 15%).",
    },
    "Name Remembered": {
        "name": "Name Remembered",
        "summary": "Your renown decays half as fast.",
    },
    "Incense from Shrines": {
        "name": "Incense from Shrines",
        "summary": "Each shrine you own generates seasonal Incense scaled by regional population.",
    },
    "Temple Fair": {
        "name": "Temple Fair",
        "summary": "Festival months double shrine Incense output.",
    },
    "Offerings": {
        "name": "Offerings",
        "summary": "Incense may be spent as spirit stones at a modest rate.",
    },
    "Holy Ground": {
        "name": "Holy Ground",
        "summary": "Fights in regions with your shrines count as home ground and grant +15% ward strength.",
    },
    "Build a Shrine": {
        "name": "Build a Shrine",
        "summary": "Build a shrine in any region where you have completed a quest.",
    },
    "Shrine Ward": {
        "name": "Shrine Ward",
        "summary": "NPC events below your realm cannot desecrate your shrines.",
    },
    "Divine Majesty": {
        "name": "Divine Majesty",
        "summary": "Gain +5 pp evade plus +1 pp per 1,000 renown (cap +10 pp).",
    },
    "Kneel": {
        "name": "Kneel",
        "summary": "Foes two realms below you have their first art delayed 2 s.",
    },
    "Terrible Face": {
        "name": "Terrible Face",
        "summary": "Foe Wind and Thunder buff stacks grow 25% slower.",
    },
    "Answer Prayers": {
        "name": "Answer Prayers",
        "summary": "Answer mortal prayer events to earn Incense and renown; ignoring them loses Incense.",
    },
    "Small Miracle": {
        "name": "Small Miracle",
        "summary": "Once a season heal a mortal NPC's sickness for +20 Incense.",
    },
    "Divine Light": {
        "name": "Divine Light",
        "summary": "Your Light hits deal +10% damage on holy ground.",
    },
    "Worshipped, Therefore Mighty": {
        "name": "Worshipped, Therefore Mighty",
        "summary": "Burn Incense's cap rises to L5 +60 and also grants +1% max health per 10 Incense. Closes: Without Incense spent, your hits deal 25% less (L2 -25).",
    },
    "A God of This Land": {
        "name": "A God of This Land",
        "summary": "Holy Ground extends to neighbouring regions as well. Closes: Outside regions with your shrines, your wards are 20% weaker.",
    },
    "The Faith Never Fades": {
        "name": "The Faith Never Fades",
        "summary": "Incense never decays and shrines produce 50% more. Closes: You cannot leave regions containing your shrines for more than a year at a time.",
    },

    # --- 13. Vô Cực Đạo (vo_cuc) ---
    "Formless": {
        "name": "Formless",
        "summary": "Tag-named Silence and type-named Sundered cannot be placed on you, and Exposed on you is halved.",
    },
    "No Target": {
        "name": "No Target",
        "summary": "The foe's first art each fight is evaded for certain.",
    },
    "Empty Shape": {
        "name": "Empty Shape",
        "summary": "Exposed and Sundered on you last 1 pulse less.",
    },
    "Unbounded": {
        "name": "Unbounded",
        "summary": "Gain 1 Boundless stack every second of the fight (no cap): L5 +1 per stack.",
    },
    "Early Seed": {
        "name": "Early Seed",
        "summary": "Start each fight with 8 Boundless stacks.",
    },
    "Past the Limit": {
        "name": "Past the Limit",
        "summary": "Once L5 hits its cap, further Boundless stacks add +0.5% crit damage each.",
    },
    "Return to One": {
        "name": "Return to One",
        "summary": "Gain L5 equal to 25% of your highest layer among L2 and L4 (cap +25) while unbalanced.",
    },
    "Single Breath": {
        "name": "Single Breath",
        "summary": "While all slotted arts share one element, your arts cost 15% less.",
    },
    "One Path": {
        "name": "One Path",
        "summary": "While holding only this Dao, gain +10% to all stat lines in it.",
    },
    "Emptiness Is Form": {
        "name": "Emptiness Is Form",
        "summary": "Your hits gain L5 +1 per 2% of your max linh lực missing (cap +30).",
    },
    "Empty Vessel": {
        "name": "Empty Vessel",
        "summary": "While below 20% linh lực, your art costs are halved.",
    },
    "Void Ward": {
        "name": "Void Ward",
        "summary": "Your ward shields are 20% stronger while below 30% linh lực.",
    },
    "The First Breath": {
        "name": "The First Breath",
        "summary": "The first firing of each art in a fight deals L5 +40.",
    },
    "Beginning": {
        "name": "Beginning",
        "summary": "Your first art each fight fires at 1 s.",
    },
    "Before Taiji": {
        "name": "Before Taiji",
        "summary": "Your first art hit each fight gains 50% ward-shield bypass.",
    },
    "Beyond Limit": {
        "name": "Beyond Limit",
        "summary": "Unbounded grants 2 Boundless stacks per second after 20 s. Closes: Your hits deal 30% less for the first 15 s (L2 -30).",
    },
    "Limitless Births Taiji": {
        "name": "Limitless Births Taiji",
        "summary": "Raise your lowest layer among L2 and L4 to your second-highest layer's points. Closes: Your L1 (increased) bonuses count at half.",
    },
    "The Great Void": {
        "name": "The Great Void",
        "summary": "Emptiness Is Form grants L5 +1 per 1% missing linh lực (cap +70). Closes: Your linh lực regeneration is 0.",
    },
    "The Formless Form": {
        "name": "The Formless Form",
        "summary": "You are immune to every curse for the first 10 s of each fight. Closes: Your own tag-scoped modifiers count at half.",
    },

    # --- 14. Vũ Đạo (vu_dance) ---
    "On the Beat": {
        "name": "On the Beat",
        "summary": "Art hits landing on a pulse beat deal L5 +60.",
    },
    "Keep Time": {
        "name": "Keep Time",
        "summary": "Art cooldowns within 5% of a pulse multiple snap to the pulse.",
    },
    "Syncopation": {
        "name": "Syncopation",
        "summary": "Off-beat hits apply 1 Wind debuff stack for 4 pulses.",
    },
    "Spin": {
        "name": "Spin",
        "summary": "Alternating art form or element grants 1 Spin (cap 10, decays 1/s): L5 +3 per Spin.",
    },
    "Turn Away": {
        "name": "Turn Away",
        "summary": "Each Spin grants +0.5 pp evade.",
    },
    "Seven Colours": {
        "name": "Seven Colours",
        "summary": "With 4+ element arts slotted, your element stacks last 1 pulse longer.",
    },
    "Grace": {
        "name": "Grace",
        "summary": "Each art fired grants +1 pp evade for 3 s (cap +10); evading refunds 10% of your last art's cost.",
    },
    "Bow and Turn": {
        "name": "Bow and Turn",
        "summary": "Evade the first critical hit aimed at you each fight.",
    },
    "Trailing Silk": {
        "name": "Trailing Silk",
        "summary": "While you have evaded in the last 2 s, regenerate 50% faster.",
    },
    "Sword Dance": {
        "name": "Sword Dance",
        "summary": "When you evade, advance your next sword art timer by 0.5 s and empower it with L5 +15.",
    },
    "Flourish": {
        "name": "Flourish",
        "summary": "Your sword crits grant 2 Spin.",
    },
    "Ribbon Edge": {
        "name": "Ribbon Edge",
        "summary": "Your sword hits apply 1 Wind debuff stack for 4 pulses.",
    },
    "Never the Same Dance": {
        "name": "Never the Same Dance",
        "summary": "Your arts gain L5 +5 per distinct art fired in the last 8 s (cap +30).",
    },
    "Encore": {
        "name": "Encore",
        "summary": "Once per fight after every slotted art has fired, your next art costs nothing.",
    },
    "Variation": {
        "name": "Variation",
        "summary": "Firing the same art twice in a row costs 25% more, rewarding variety.",
    },
    "The Fight Is a Dance": {
        "name": "The Fight Is a Dance",
        "summary": "On the Beat triggers on any art hit within 50 ms of a pulse. Closes: Your off-beat art hits deal 20% less (L2 -20).",
    },
    "Rainbow Robe": {
        "name": "Rainbow Robe",
        "summary": "Spin's cap rises to 20 and it does not decay while you keep alternating. Closes: Two arts of the same form and element cannot both be slotted.",
    },
    "Feather Dance": {
        "name": "Feather Dance",
        "summary": "Grace's evade bonus may exceed evade_cap by +5 pp. Closes: Your max health is 25% lower.",
    },

    # --- 15. Xạ Đạo (xa) ---
    "Full Draw": {
        "name": "Full Draw",
        "summary": "A slow bow art held ready by its guard gains L5 +5 per second held (cap +40) for its next firing.",
    },
    "Patient Aim": {
        "name": "Patient Aim",
        "summary": "Your slow bow arts cannot be evaded.",
    },
    "Loosed": {
        "name": "Loosed",
        "summary": "After firing a slow bow art, your basic attack deals L5 +20 for 3 s.",
    },
    "Rain of Arrows": {
        "name": "Rain of Arrows",
        "summary": "Quick bow arts split into 3 arrows at 40% each (120% total), each counting as a separate hit.",
    },
    "Scatter": {
        "name": "Scatter",
        "summary": "Each landed arrow applies 1 Wind debuff stack for 3 pulses.",
    },
    "Quick Hands": {
        "name": "Quick Hands",
        "summary": "Your bow basic attack hits twice at 55% each.",
    },
    "Never a Miss": {
        "name": "Never a Miss",
        "summary": "Spare accuracy above the foe's evade converts 2:1 into crit chance inside crit_cap.",
    },
    "Called Shot": {
        "name": "Called Shot",
        "summary": "Your first bow crit each fight applies Exposed for 1 pulse.",
    },
    "Eye on the Heart": {
        "name": "Eye on the Heart",
        "summary": "Bow crits against foes above 80% health deal L5 +15.",
    },
    "Spirit Arrows": {
        "name": "Spirit Arrows",
        "summary": "Pay bow arts in thần thức instead of linh lực, freeing your linh lực pool for wards.",
    },
    "Thought Arrow": {
        "name": "Thought Arrow",
        "summary": "Bow hits deal L5 +1 per 4% thần thức advantage over the foe (cap +15).",
    },
    "Unseen Shaft": {
        "name": "Unseen Shaft",
        "summary": "Your bow hits cannot be blocked.",
    },
    "The Hunt": {
        "name": "The Hunt",
        "summary": "Defeated creatures drop +1 material roll and initiated hunts count as foreseen fights.",
    },
    "Wounded Prey": {
        "name": "Wounded Prey",
        "summary": "Deal L5 +15 to creatures below 50% health.",
    },
    "Track the Fleeing": {
        "name": "Track the Fleeing",
        "summary": "Foes bearing 5+ Wind debuff stacks cannot escape from you.",
    },
    "Shooting the Suns": {
        "name": "Shooting the Suns",
        "summary": "Full Draw's cap rises to L5 +70. Closes: You cannot slot a quick art, and your bow arts cost 25% more.",
    },
    "Ten Thousand Arrows": {
        "name": "Ten Thousand Arrows",
        "summary": "Rain of Arrows fires 5 arrows at 26% each. Closes: Your bow crits deal 30% less extra crit damage.",
    },
    "The Hawk Never Misses": {
        "name": "The Hawk Never Misses",
        "summary": "Your hits cannot be evaded. Closes: Never a Miss grants no crit, and your crit damage is -20%.",
    },
    "Mind Bow": {
        "name": "Mind Bow",
        "summary": "Spirit Arrows applies to every art you slot. Closes: Your artifacts cost 50% more thần thức.",
    },
}
