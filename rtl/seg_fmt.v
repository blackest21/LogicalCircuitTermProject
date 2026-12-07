// 7-segment 표시 내용
// 8자리 계기판: D1-D2 수위%(100%는 FU), D3-D4 수온, D5-D6 CdS 값%, D7 드럼 방향(F/r/-), D8 드럼 속도  예) 70.40.93.F1
// ADC 점검 화면(대기 중 DIP4 ON): D1-D4 = SPI 프레임 원본 16진, D6-D8 = turb 0~255
// 1자리: 대기 = 설정 헹굼, 동작 중 = 남은 헹굼, 오류 = E 깜박
module seg_fmt(state, dbg, lvl, temp, turb, raw16, dir, spd, rinse_tot, rinse_done, blink, chars, dps, seg1);

`include "washer_defs.vh"

input [4:0] state;
input dbg;
input [7:0] lvl, turb;
input [6:0] temp;
input [15:0] raw16;
input [1:0] dir;
input [2:0] spd;
input [3:0] rinse_tot;
input [2:0] rinse_done;
input blink;
output [39:0] chars;
output [7:0] dps;
output [7:0] seg1;

localparam C_R = 5'd16, C_DASH = 5'd17, C_BLANK = 5'd18, C_E = 5'd14, C_F = 5'd15, C_U = 5'd19;

wire [15:0] lx = lvl * 8'd201;   // 수위: x*201>>9 : 0~255 -> 0~100
wire [13:0] tx = turb * 5'd25;   // CdS: x*25>>6 : 0~255 -> 0~99
wire [11:0] b_l, b_t, b_u, b_raw;
bin2bcd u_l({1'b0, lx[15:9]}, b_l);
bin2bcd u_t({1'b0, temp}, b_t);
bin2bcd u_u(tx[13:6], b_u);
bin2bcd u_r(turb, b_raw);

wire show_dbg = dbg && (state == S_IDLE);
wire [4:0] dch = (dir == 2'd1) ? C_F : (dir == 2'd2) ? C_R : C_DASH;
wire [9:0]  lvd   = (b_l[11:8] != 0) ? {C_F, C_U} : {1'b0, b_l[7:4], 1'b0, b_l[3:0]};   // 100% = FU(FULL)
wire [39:0] meter = {lvd, 1'b0, b_t[7:4], 1'b0, b_t[3:0],
                     1'b0, b_u[7:4], 1'b0, b_u[3:0], dch, 2'b00, spd};
wire [39:0] adcv  = {1'b0, raw16[15:12], 1'b0, raw16[11:8], 1'b0, raw16[7:4], 1'b0, raw16[3:0],
                     C_BLANK, 1'b0, b_raw[11:8], 1'b0, b_raw[7:4], 1'b0, b_raw[3:0]};
assign chars = (show_dbg) ? adcv : meter;
assign dps   = (show_dbg) ? 8'b0001_0000 : 8'b0101_0100;   // 계기판은 D2, D4, D6 점

wire [3:0] left = rinse_tot - rinse_done;
reg [4:0] c1;
always @(*) begin
 if (state == S_ERR) c1 = (blink) ? C_E : C_BLANK;
 else if (state == S_IDLE) c1 = {1'b0, rinse_tot};
 else c1 = {1'b0, left};
end
seg_dec u_1(c1, 1'b0, seg1);

endmodule
