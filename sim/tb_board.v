`timescale 1ms/1us
// board_test_top 짧은 시험: 키 5를 누르면 LCD에 KEY 05, 탈수 모드(DIP 100)에서 드럼이 돈다
module tb_board;
reg clk = 0;
always #0.5 clk = ~clk;
reg [11:0] key = 0;
reg [7:0] dip = 0;
wire [7:0] led, ar_seg, ar_com, seg, dac_d, lcd_d;
wire [3:0] f_r, f_g, f_b, step;
wire lcd_e, lcd_rs, lcd_rw, servo, piezo, dac_csn, dac_wrn, dac_ldacn, dac_ab, spi_cs, spi_sck;
wire [11:0] key_w = key;           // key 포트가 inout이라 wire로 연결
board_test_top #(.CLK_HZ(1000)) dut(clk, key_w, dip, led, ar_seg, ar_com, seg, f_r, f_g, f_b,
  lcd_e, lcd_rs, lcd_rw, lcd_d, servo, step, piezo,
  dac_d, dac_csn, dac_wrn, dac_ldacn, dac_ab, spi_cs, spi_sck, 1'b0, 1'b0);
integer err = 0;

// ---- 행렬 키패드(KEY_MODE = 1) 시험: 10 kHz로 돌린다(행 1 ms = 10클럭 > 열 동기화 2클럭)
reg mclk = 0;
always #0.05 mclk = ~mclk;
reg [7:0] dip_m = 0;
reg [11:0] pressed = 0;                 // pressed[n-1] = 키 n (r = (n-1)/3, c = (n-1)%3)
wire [11:0] key_m;
wire [7:0] led_m, ar_seg_m, ar_com_m, seg_m, dac_d_m, lcd_d_m;
wire [3:0] f_r_m, f_g_m, f_b_m, step_m;
wire lcd_e_m, lcd_rs_m, lcd_rw_m, servo_m, piezo_m, dac_csn_m, dac_wrn_m, dac_ldacn_m, dac_ab_m, spi_cs_m, spi_sck_m;
board_test_top #(.CLK_HZ(10000), .KEY_MODE(1)) mdut(mclk, key_m, dip_m, led_m, ar_seg_m, ar_com_m, seg_m,
  f_r_m, f_g_m, f_b_m, lcd_e_m, lcd_rs_m, lcd_rw_m, lcd_d_m, servo_m, step_m, piezo_m,
  dac_d_m, dac_csn_m, dac_wrn_m, dac_ldacn_m, dac_ab_m, spi_cs_m, spi_sck_m, 1'b0, 1'b0);
// 키패드 모델: 행 핀은 풀다운, 열 핀은 "눌린 키가 있는 행이 1로 구동되면 1"
wire [3:0] rh = {key_m[5] === 1'b1, key_m[6] === 1'b1, key_m[7] === 1'b1, key_m[8] === 1'b1};   // rh[r]
assign key_m[4:0] = 5'b0;
pulldown pd5(key_m[5]); pulldown pd6(key_m[6]); pulldown pd7(key_m[7]); pulldown pd8(key_m[8]);
genvar c;
generate
 for (c = 0; c < 3; c = c + 1) begin : g_col
  assign key_m[11-c] = (pressed[c] & rh[0]) | (pressed[3+c] & rh[1]) | (pressed[6+c] & rh[2]) | (pressed[9+c] & rh[3]);
 end
endgenerate
integer n, multi = 0, drv_direct = 0;
always @(posedge mclk) if (dip_m[7] && (rh[0] + rh[1] + rh[2] + rh[3] != 1)) multi = multi + 1;   // 행은 항상 하나만
always @(posedge clk) if (dut.k_oe != 0) drv_direct = drv_direct + 1;                          // 개별 핀 모드는 구동 없음
always begin
 #5 dip = 8'b1000_0000;
 #50 key[4] = 1; #30 key[4] = 0; #30;
 if (dut.line2 !== "KEY 05 SPD0 DIR0") begin err = err + 1; $display("FAIL |%s|", dut.line2); end
 dip = 8'b1001_1100;            // 탈수, 강
 #2000;
 $display("|%s| |%s| step=%b spd=%0d", dut.line1, dut.line2, step, dut.spd);
 if (dut.spd != 7 || dut.dir != 1) err = err + 1;
 // 행렬 모드: 키 1~12를 하나씩 눌러 번호 확인
 dip_m = 8'b1000_0000; #20;
 for (n = 1; n <= 12; n = n + 1) begin
  pressed[n-1] = 1; #30; pressed[n-1] = 0; #30;
  if (mdut.last_key != n) begin err = err + 1; $display("FAIL matrix key %0d -> %0d", n, mdut.last_key); end
 end
 if (multi != 0) begin err = err + 1; $display("FAIL matrix: %0d clocks with != 1 row driven", multi); end
 if (drv_direct != 0) begin err = err + 1; $display("FAIL direct mode drove key pins"); end
 $display("matrix keypad: keys 1-12 -> last_key 1-12, one row at a time");
 if (err == 0) $display("BOARD PASS"); else $display("BOARD FAIL %0d", err);
 $finish;
end
endmodule
