// 7-segment 표시 내용
// 8자리 계기판: D1-D2 수위%(100%는 FU), D3-D4 수온, D5-D6 CdS 값%, D7 드럼 방향(F/r/-), D8 드럼 속도  예) 70.40.93.F1
// ADC 점검 화면(대기 중 DIP4 ON): D1-D4 = SPI 프레임 원본 16진, D6-D8 = turb 0~255
// 1자리: 대기 = 설정 헹굼, 동작 중 = 남은 헹굼, 오류 = E 깜박
module seg_fmt(state, dbg, lvl, temp, turb, raw16, dir, spd, rinse_tot, rinse_done, blink, chars, dps, seg1);

`include "washer_defs.vh"

input [4:0] state;
input dbg;                                  // DIP4: 대기 중 점검 화면
input [7:0] lvl, turb;
input [6:0] temp;
input [15:0] raw16;
input [1:0] dir;
input [2:0] spd;
input [3:0] rinse_tot;
input [2:0] rinse_done;
input blink;
output [39:0] chars;                        // 8자리 글자 코드(한 자리 5비트)
output [7:0] dps;                           // 자리마다 소수점
output [7:0] seg1;                          // 1자리 7-segment 출력

localparam C_R = 5'd16, C_DASH = 5'd17, C_BLANK = 5'd18, C_E = 5'd14, C_F = 5'd15, C_U = 5'd19;

wire [15:0] lx = lvl * 8'd201;   // 수위: x*201>>9 : 0~255 -> 0~100
wire [13:0] tx = turb * 5'd25;   // CdS: x*25>>6 : 0~255 -> 0~99
wire [11:0] b_l, b_t, b_u, b_raw;
bin2bcd u_l({1'b0, lx[15:9]}, b_l);         // 수위를 십진수 자리로
bin2bcd u_t({1'b0, temp}, b_t);             // 수온
bin2bcd u_u(tx[13:6], b_u);                 // CdS %
bin2bcd u_r(turb, b_raw);                   // CdS 원래 값(0~255)

wire show_dbg = dbg && (state == S_IDLE);   // 대기 중에 DIP4를 올렸을 때만 점검 화면
wire [4:0] dch = (dir == 2'd1) ? C_F : (dir == 2'd2) ? C_R : C_DASH;  // 드럼 방향: F 정회전, r 역회전, - 정지
wire [9:0]  lvd   = (b_l[11:8] != 0) ? {C_F, C_U} : {1'b0, b_l[7:4], 1'b0, b_l[3:0]};   // 100% = FU(FULL)
wire [39:0] meter = {lvd, 1'b0, b_t[7:4], 1'b0, b_t[3:0],  // 평소 화면: 수위, 수온
                     1'b0, b_u[7:4], 1'b0, b_u[3:0], dch, 2'b00, spd};  // CdS, 방향, 속도
wire [39:0] adcv  = {1'b0, raw16[15:12], 1'b0, raw16[11:8], 1'b0, raw16[7:4], 1'b0, raw16[3:0],  // 점검 화면: ADC 원본 16비트
                     C_BLANK, 1'b0, b_raw[11:8], 1'b0, b_raw[7:4], 1'b0, b_raw[3:0]};  // CdS 값 세 자리
assign chars = (show_dbg) ? adcv : meter;   // 둘 중 하나를 고른다
assign dps   = (show_dbg) ? 8'b0001_0000 : 8'b0101_0100;   // 계기판은 D2, D4, D6 점

wire [3:0] left = rinse_tot - rinse_done;   // 남은 헹굼 횟수
reg [4:0] c1;
always @(*) begin
 if (state == S_ERR) c1 = (blink) ? C_E : C_BLANK;  // 오류: E 깜박임
 else if (state == S_IDLE) c1 = {1'b0, rinse_tot};  // 대기: 설정한 헹굼 횟수
 else c1 = {1'b0, left};                    // 진행 중: 남은 헹굼 횟수
end
seg_dec u_1(c1, 1'b0, seg1);

endmodule
