// 코스 표 (조합회로)
// course: 0 표준, 1 쾌속, 2 울·섬세, 3 탈수만 (washer_defs.vh의 C_*)
// 물 높이는 코스의 기본값(water_def, 10% 단위)으로 시작하고, 대기 중 '5' 키로 10~100%를 고른다 (washer_ctrl의 water_sel)
module course_rom(course, temp_def, wash_m, rinse_def, spin_def, water_def, delicate);
input [2:0] course;
output reg [1:0] temp_def;    // 0 냉수, 1 30C, 2 40C, 3 60C
output reg [4:0] wash_m;      // 세탁 분
output reg [2:0] rinse_def;   // 기본 헹굼 횟수
output reg [1:0] spin_def;    // 0 없음, 1 약, 2 중, 3 강
output reg [3:0] water_def;   // 물 높이 / 10 (1~10 = 10~100%)
output reg delicate;          // 섬세 드럼 패턴

always @(*) begin
 case (course)
  3'd0: begin temp_def = 2'd2; wash_m = 5'd12; rinse_def = 3'd2; spin_def = 2'd3; water_def = 4'd7; delicate = 0; end  // 표준: 40도, 세탁 12분, 헹굼 2회, 탈수 강, 물 70%
  3'd1: begin temp_def = 2'd0; wash_m = 5'd5;  rinse_def = 3'd1; spin_def = 2'd2; water_def = 4'd5; delicate = 0; end  // 쾌속: 냉수, 세탁 5분, 헹굼 1회, 탈수 중, 물 50%
  3'd2: begin temp_def = 2'd1; wash_m = 5'd8;  rinse_def = 3'd2; spin_def = 2'd1; water_def = 4'd7; delicate = 1; end  // 울·섬세: 30도, 세탁 8분, 헹굼 2회, 탈수 약, 물 70%
  default: begin temp_def = 2'd0; wash_m = 5'd0; rinse_def = 3'd0; spin_def = 2'd3; water_def = 4'd0; delicate = 0; end  // 탈수만: 물과 헹굼 없음, 탈수 강
 endcase
end

endmodule
