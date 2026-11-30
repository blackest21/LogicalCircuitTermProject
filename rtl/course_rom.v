// 코스 표 (조합회로)
// course: 0 표준, 1 쾌속, 2 울·섬세, 3 이불, 4 탈수만
// fd_m  : 급수+배수 1회에 걸리는 분(남은 시간 추정용)
module course_rom(course, tgt, temp_def, wash_m, rinse_def, spin_def, fd_m, delicate);
input [2:0] course;
output reg [7:0] tgt;         // 목표 수위
output reg [1:0] temp_def;    // 0 냉수, 1 30C, 2 40C, 3 60C
output reg [4:0] wash_m;      // 세탁 분
output reg [2:0] rinse_def;   // 기본 헹굼 횟수
output reg [1:0] spin_def;    // 0 없음, 1 약, 2 중, 3 강
output reg [2:0] fd_m;
output reg delicate;          // 섬세 드럼 패턴

always @(*) begin
 case (course)
  3'd0: begin tgt = 8'd170; temp_def = 2'd2; wash_m = 5'd12; rinse_def = 3'd2; spin_def = 2'd3; fd_m = 3'd4; delicate = 0; end
  3'd1: begin tgt = 8'd120; temp_def = 2'd0; wash_m = 5'd5;  rinse_def = 3'd1; spin_def = 2'd2; fd_m = 3'd3; delicate = 0; end
  3'd2: begin tgt = 8'd170; temp_def = 2'd1; wash_m = 5'd8;  rinse_def = 3'd2; spin_def = 2'd1; fd_m = 3'd4; delicate = 1; end
  3'd3: begin tgt = 8'd230; temp_def = 2'd2; wash_m = 5'd15; rinse_def = 3'd3; spin_def = 2'd2; fd_m = 3'd5; delicate = 0; end
  default: begin tgt = 8'd0; temp_def = 2'd0; wash_m = 5'd0; rinse_def = 3'd0; spin_def = 2'd3; fd_m = 3'd1; delicate = 0; end
 endcase
end

endmodule
